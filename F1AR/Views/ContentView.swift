import SwiftUI
import AVFoundation

struct ContentView: View {
    @StateObject private var viewModel = RaceViewModel()
    @State private var selectedSessionKey: Int?
    
    // State variables to manage the AR flow
    @State private var isTrackPlaced = false
    @State private var isUpgradingModel = false
    @State private var isPlacementFinalized = false

    var body: some View {
        ZStack {
            if selectedSessionKey == nil {
                RaceSelectionView(viewModel: viewModel, selectedSessionKey: $selectedSessionKey)
            } else {
                // The AR View and its UI are in a ZStack
                ZStack {
                    // The AR View is always in the background
                    ARViewContainer(
                        sessionKey: $selectedSessionKey,
                        isTrackPlaced: $isTrackPlaced,
                        isUpgrading: $isUpgradingModel,
                        onUpgradeComplete: {
                            // This closure is called by the coordinator when the HQ model is loaded
                            isPlacementFinalized = true
                            isUpgradingModel = false // Hide the loading screen
                        }
                    )
                    .edgesIgnoringSafeArea(.all)

                    // UI Overlay
                    VStack {
                        // Top-aligned UI elements
                        if isPlacementFinalized {
                            HStack {
                                Spacer()
                                // Exit button appears only when placement is finalized
                                Button(action: {
                                    selectedSessionKey = nil
                                }) {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.largeTitle)
                                        .foregroundStyle(.white.opacity(0.7), .white.opacity(0.2))
                                }
                                .padding()
                            }
                        }
                        
                        Spacer() // Pushes content to the bottom
                        
                        if isPlacementFinalized {
                            // Show the media player after placement is finalized
                            MediaPlayerView()
                                .transition(.move(edge: .bottom).combined(with: .opacity))
                        } else {
                            // Show placement instructions and buttons
                            placementUI()
                                .transition(.opacity.animation(.easeInOut))
                        }
                    }
                    .padding(.vertical, 40)
                    .animation(.spring(response: 0.5, dampingFraction: 0.8), value: isPlacementFinalized)
                }
                
                // Loading screen overlay
                if isUpgradingModel {
                    Rectangle()
                        .fill(.black)
                        .ignoresSafeArea()
                        .transition(.opacity)
                    ProgressView()
                        .progressViewStyle(.circular)
                        .tint(.white)
                        .scaleEffect(2)
                }
            }
        }
        .animation(.easeInOut, value: isUpgradingModel)
        .onChange(of: selectedSessionKey) {
            if selectedSessionKey == nil {
                // Reset all states when the user goes back to the selection screen
                isTrackPlaced = false
                isUpgradingModel = false
                isPlacementFinalized = false
            }
        }
    }
    
    /// The UI shown during the track placement phase.
    @ViewBuilder
    private func placementUI() -> some View {
        VStack(spacing: 20) {
            if !isTrackPlaced {
                Text("Tap a blue surface to place the track")
                    .font(.headline)
                    .foregroundColor(.white)
                    .padding()
                    .background(.black.opacity(0.5))
                    .cornerRadius(15)
                    .transition(.opacity.animation(.easeInOut(duration: 0.3)))
            } else {
                // Show the "Ready" button once the track is placed
                Button(action: {
                    isUpgradingModel = true
                }) {
                    Label("Ready", systemImage: "checkmark.circle.fill")
                        .font(.headline.weight(.bold))
                        .padding(.horizontal, 30)
                        .padding(.vertical, 15)
                }
                .tint(.green)
                .buttonStyle(.borderedProminent)
                .shadow(radius: 10)
                .transition(.scale.combined(with: .opacity))
            }
            
            Button("Reset") {
                selectedSessionKey = nil
            }
            .padding()
            .background(Color.f1Red)
            .foregroundColor(.white)
            .cornerRadius(10)
            .fontWeight(.bold)
        }
    }
}

// MARK: - Media Player View
struct MediaPlayerView: View {
    @State private var isPlaying = false
    @State private var progress: Double = 0.0 // 0.0 to 1.0
    @State private var currentTime: TimeInterval = 0
    private let totalDuration: TimeInterval = 2 * 60 * 60 + 15 * 60 // Example: 2h 15m
    
    // Use a timer to simulate playback
    @State private var timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 12) {
            // Timeline Slider
            Slider(value: $progress, in: 0...1) { editing in
                if editing {
                    // Pause the timer while seeking
                    timer.upstream.connect().cancel()
                } else {
                    // Update current time and restart timer
                    currentTime = progress * totalDuration
                    timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
                }
            }
            .tint(Color.f1Red)

            // Time Labels
            HStack {
                Text(timeString(from: currentTime))
                Spacer()
                Text(timeString(from: totalDuration))
            }
            .font(.caption.monospaced())
            .foregroundColor(.white)

            // Player Controls
            HStack(spacing: 40) {
                Button(action: { seek(by: -15) }) {
                    Image(systemName: "gobackward.15")
                }
                
                Button(action: { isPlaying.toggle() }) {
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 44))
                }
                
                Button(action: { seek(by: 15) }) {
                    Image(systemName: "goforward.15")
                }
            }
            .font(.largeTitle)
            .foregroundColor(.white)
        }
        .padding(.vertical, 20)
        .padding(.horizontal, 30)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 30))
        .onReceive(timer) { _ in
            guard isPlaying, currentTime < totalDuration else { return }
            currentTime += 1
            progress = currentTime / totalDuration
        }
        .onDisappear {
            // Stop the timer when the view disappears
            timer.upstream.connect().cancel()
        }
    }
    
    /// Seeks the playback time by a given interval.
    private func seek(by seconds: TimeInterval) {
        let newTime = currentTime + seconds
        currentTime = max(0, min(newTime, totalDuration))
        progress = currentTime / totalDuration
    }
    
    /// Formats a time interval into a HH:MM:SS or MM:SS string.
    private func timeString(from interval: TimeInterval) -> String {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = interval >= 3600 ? [.hour, .minute, .second] : [.minute, .second]
        formatter.zeroFormattingBehavior = .pad
        return formatter.string(from: interval) ?? "00:00"
    }
}


#Preview {
    ContentView()
}
