import SwiftUI
import RealityKit
import ARKit
import Combine

struct ARViewContainer: UIViewRepresentable {
    @Binding var sessionKey: Int?
    @Binding var isTrackPlaced: Bool
    @Binding var isUpgrading: Bool
    let onUpgradeComplete: () -> Void

    func makeUIView(context: Context) -> ARView {
        let arView = ARView(frame: .zero)
        arView.session.delegate = context.coordinator
        let config = ARWorldTrackingConfiguration()
        config.planeDetection = [.horizontal]
        arView.session.run(config, options: [])
        context.coordinator.view = arView
        let tapGesture = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap))
        arView.addGestureRecognizer(tapGesture)
        return arView
    }

    func updateUIView(_ uiView: ARView, context: Context) {
        if isUpgrading && !context.coordinator.isCurrentlyUpgrading {
            Task {
                await context.coordinator.upgradeModel()
            }
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self, onUpgradeComplete: onUpgradeComplete)
    }

    // MARK: - Coordinator
    @MainActor
    class Coordinator: NSObject, ARSessionDelegate {
        var parent: ARViewContainer
        var view: ARView?
        var trackAnchor: AnchorEntity?
        var planeIndicators: [UUID: ModelEntity] = [:]
        var onUpgradeComplete: () -> Void
        var isCurrentlyUpgrading = false

        init(parent: ARViewContainer, onUpgradeComplete: @escaping () -> Void) {
            self.parent = parent
            self.onUpgradeComplete = onUpgradeComplete
        }

        @objc func handleTap(_ recognizer: UITapGestureRecognizer) {
            guard let view = self.view, let sessionKey = parent.sessionKey, !isCurrentlyUpgrading else { return }

            let tapLocation = recognizer.location(in: view)
            let results = view.raycast(from: tapLocation, allowing: .existingPlaneGeometry, alignment: .horizontal)

            if let firstResult = results.first {
                if let trackAnchor = self.trackAnchor {
                    trackAnchor.transform = Transform(matrix: firstResult.worldTransform)
                } else {
                    Task {
                        if let lqModel = await self.loadAndConfigureModel(for: sessionKey, isHQ: false) {
                            let wrapperEntity = ModelEntity()
                            wrapperEntity.addChild(lqModel)
                            
                            // Apply scale and rotation to the WRAPPER.
                            let radians = -Float.pi / 2
                            wrapperEntity.transform.rotation = simd_quatf(angle: radians, axis: [1, 0, 0])
                            wrapperEntity.scale = [0.015, 0.015, 0.015] // Made LQ model smaller

                            // Shift the LQ model down slightly into the surface
                            lqModel.position.z = -0.1

                            let anchor = AnchorEntity(raycastResult: firstResult)
                            anchor.addChild(wrapperEntity)
                            
                            self.view?.scene.addAnchor(anchor)
                            self.trackAnchor = anchor
                            self.parent.isTrackPlaced = true
                        }
                    }
                }
            }
        }

        func upgradeModel() async {
            guard !isCurrentlyUpgrading,
                  let trackAnchor = self.trackAnchor,
                  let wrapperEntity = trackAnchor.children.first as? ModelEntity,
                  let sessionKey = parent.sessionKey else {
                return
            }
            
            isCurrentlyUpgrading = true

            guard let hqTrackName = highQualityTrackName(for: sessionKey) else {
                await finalizePlacement()
                self.onUpgradeComplete()
                return
            }
            
            if let hqModel = await self.loadAndConfigureModel(named: hqTrackName, isHQ: true) {
                // The HQ model is already flat, so we reset the wrapper's rotation before adding it.
                wrapperEntity.transform.rotation = simd_quatf(angle: 0, axis: [1, 0, 0])
                
                // Set the final, larger scale for the HQ model.
                wrapperEntity.scale = [0.03, 0.03, 0.03]
                
                wrapperEntity.children.removeAll()
                wrapperEntity.addChild(hqModel)
                
                await self.finalizePlacement()
                self.onUpgradeComplete()
            } else {
                self.isCurrentlyUpgrading = false
            }
        }
        
        func finalizePlacement() {
            for (_, indicator) in planeIndicators {
                indicator.removeFromParent()
            }
            planeIndicators.removeAll()
        }

        func loadAndConfigureModel(for sessionKey: Int, isHQ: Bool) async -> ModelEntity? {
            let trackFileName = isHQ ? highQualityTrackName(for: sessionKey) ?? "" : trackName(for: sessionKey)
            guard !trackFileName.isEmpty else { return nil }
            return await self.loadAndConfigureModel(named: trackFileName, isHQ: isHQ)
        }

        private func loadAndConfigureModel(named trackFileName: String, isHQ: Bool) async -> ModelEntity? {
            do {
                // We no longer adjust the model's position, assuming the origin is correct in the USDZ file.
                let loadedModel = try await ModelEntity(named: trackFileName)
                return loadedModel
            } catch {
                print("🛑 ERROR: Failed to load model '\(trackFileName)'. Error: \(error.localizedDescription)")
                return nil
            }
        }

        private func trackName(for sessionKey: Int) -> String {
            switch sessionKey {
            case 7953: return "Bahrain International Circuit.usdz"
            case 9475: return "Monaco Circuit.usdz"
            case 9476: return "Silverstone Circuit.usdz"
            default: return "Spa Francorchamps.usdz"
            }
        }
        
        private func highQualityTrackName(for sessionKey: Int) -> String? {
            if sessionKey == 7953 {
                 return "HQ Bahrain International Circuit.usdz"
            }
            return nil
        }

        func session(_ session: ARSession, didAdd anchors: [ARAnchor]) {
            guard !isCurrentlyUpgrading else { return }
            for anchor in anchors {
                guard let planeAnchor = anchor as? ARPlaneAnchor else { continue }
                let indicator = createPlaneIndicator(for: planeAnchor)
                let anchorEntity = AnchorEntity(anchor: planeAnchor)
                anchorEntity.addChild(indicator)
                view?.scene.addAnchor(anchorEntity)
                planeIndicators[planeAnchor.identifier] = indicator
            }
        }

        func session(_ session: ARSession, didUpdate anchors: [ARAnchor]) {
            guard !isCurrentlyUpgrading else { return }
            for anchor in anchors {
                guard let planeAnchor = anchor as? ARPlaneAnchor, let indicator = planeIndicators[planeAnchor.identifier] else { continue }
                updatePlaneIndicator(indicator, for: planeAnchor)
            }
        }

        private func createGridMaterial(color: UIColor) throws -> CustomMaterial {
            guard let device = MTLCreateSystemDefaultDevice(), let library = device.makeDefaultLibrary() else {
                throw NSError(domain: "MetalError", code: -1, userInfo: [NSLocalizedDescriptionKey: "Failed to create Metal library"])
            }
            let surfaceShader = CustomMaterial.SurfaceShader(named: "gridSurface", in: library)
            var customMaterial = try CustomMaterial(surfaceShader: surfaceShader, lightingModel: .unlit)
            customMaterial.baseColor.tint = color
            return customMaterial
        }

        private func createPlaneIndicator(for planeAnchor: ARPlaneAnchor) -> ModelEntity {
            let indicator = ModelEntity()
            let planeMesh = MeshResource.generatePlane(width: planeAnchor.planeExtent.width, depth: planeAnchor.planeExtent.height)
            do {
                let gridMaterial = try createGridMaterial(color: .cyan)
                indicator.model = ModelComponent(mesh: planeMesh, materials: [gridMaterial])
            } catch {
                let simpleMaterial = SimpleMaterial(color: UIColor.systemBlue.withAlphaComponent(0.5), isMetallic: false)
                indicator.model = ModelComponent(mesh: planeMesh, materials: [simpleMaterial])
            }
            return indicator
        }

        private func updatePlaneIndicator(_ indicator: ModelEntity, for planeAnchor: ARPlaneAnchor) {
            let updatedMesh = MeshResource.generatePlane(width: planeAnchor.planeExtent.width, depth: planeAnchor.planeExtent.height)
            indicator.model?.mesh = updatedMesh
        }
    }
}
