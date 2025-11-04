import SwiftUI

// Define the custom F1 red color for easy reuse.
extension Color {
    static let f1Red = Color(red: 210/255, green: 0/255, blue: 0/255)
}

struct RaceSelectionView: View {
    @ObservedObject var viewModel: RaceViewModel
    @Binding var selectedSessionKey: Int?
    
    private let availableYears = [2023, 2024]
    @State private var selectedYear = 2023
    
    var body: some View {
        TabView(selection: $selectedYear) {
            ForEach(availableYears, id: \.self) { year in
                RaceYearView(
                    viewModel: viewModel,
                    selectedSessionKey: $selectedSessionKey,
                    selectedYear: $selectedYear,
                    currentYear: year,
                    availableYears: availableYears
                )
                .tag(year)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .background(Color.black.edgesIgnoringSafeArea(.all))
        .animation(.interpolatingSpring(stiffness: 100, damping: 15), value: selectedYear)
        .sensoryFeedback(.selection, trigger: selectedYear)
        .onChange(of: selectedYear) {
            Task {
                await viewModel.loadSessions(year: selectedYear)
            }
        }
        .onAppear {
            Task {
                await viewModel.loadSessions(year: selectedYear)
            }
        }
    }
}

// A new view to hold the content for a single year's page.
struct RaceYearView: View {
    @ObservedObject var viewModel: RaceViewModel
    @Binding var selectedSessionKey: Int?
    @Binding var selectedYear: Int
    let currentYear: Int
    let availableYears: [Int]
    
    // State to track the last row that triggered a haptic feedback
    @State private var centeredRow: Int? = nil

    private let columns: [GridItem] = [
        GridItem(.flexible(), spacing: 16),
        GridItem(.flexible(), spacing: 16)
    ]

    var body: some View {
        ZStack {
            // --- ADDED: Animated minimalist background ---
            AnimatedBackgroundView()

            VStack(spacing: 20) {
                Text("F1 AR")
                    .font(.system(size: 40, weight: .heavy, design: .default))
                    .foregroundColor(.f1Red)

                YearSelector(availableYears: availableYears, selectedYear: $selectedYear)
                    .frame(height: 50)
                
                if viewModel.loadingYear == currentYear {
                    Spacer()
                    ProgressView().tint(.white)
                    Spacer()
                } else if let sessions = viewModel.sessionsByYear[currentYear] {
                    // --- UPDATED: ScrollView with more robust haptic feedback logic ---
                    ScrollView {
                        VStack(spacing: 16) {
                            // We iterate by row index (every 2 items)
                            ForEach(Array(stride(from: 0, to: sessions.count, by: 2)), id: \.self) { rowIndex in
                                // A row contains two cards
                                HStack(spacing: 16) {
                                    cardButton(for: sessions[rowIndex])
                                    if rowIndex + 1 < sessions.count {
                                        cardButton(for: sessions[rowIndex + 1])
                                    } else {
                                        // Add a spacer to keep left alignment for the last item if it's odd.
                                        Spacer().frame(maxWidth: .infinity)
                                    }
                                }
                                .background(GeometryReader { geometry in
                                    let frame = geometry.frame(in: .global)
                                    let screenCenter = UIScreen.main.bounds.height / 2
                                    // Check if the row's center is within the screen's center
                                    let isCentered = abs(frame.midY - screenCenter) < (geometry.size.height / 2)

                                    Color.clear
                                        .onChange(of: isCentered) {
                                            if isCentered && centeredRow != rowIndex {
                                                Haptics.shared.play(.light)
                                                centeredRow = rowIndex
                                            }
                                        }
                                })
                            }
                        }
                        .padding()
                    }
                } else {
                    Spacer()
                }
            }
        }
    }
    
    // Helper function to avoid repeating the button/card code.
    @ViewBuilder
    private func cardButton(for session: RaceSession) -> some View {
        Button(action: {
            // FIXED: Directly call haptic feedback on tap for immediate response.
            Haptics.shared.play(.heavy)
            selectedSessionKey = session.session_key
        }) {
            RaceCard(session: session)
        }
    }
}

// --- MODERN, TAPPABLE YEAR SELECTOR COMPONENT ---
struct YearSelector: View {
    let availableYears: [Int]
    @Binding var selectedYear: Int

    private var currentIndex: Int {
        availableYears.firstIndex(of: selectedYear) ?? 0
    }

    private func changeYear(by offset: Int) {
        let newIndex = currentIndex + offset
        if availableYears.indices.contains(newIndex) {
            withAnimation(.interpolatingSpring(stiffness: 100, damping: 15)) {
                selectedYear = availableYears[newIndex]
            }
        }
    }

    var body: some View {
        HStack {
            Button(action: { changeYear(by: -1) }) {
                Image(systemName: "chevron.left")
                    .font(.title2.weight(.bold))
            }
            .opacity(currentIndex > 0 ? 1 : 0)

            Spacer()
            Text(String(selectedYear))
                .font(.system(size: 28, weight: .bold, design: .default))
                .foregroundColor(.white)
            Spacer()

            Button(action: { changeYear(by: 1) }) {
                Image(systemName: "chevron.right")
                    .font(.title2.weight(.bold))
            }
            .opacity(currentIndex < availableYears.count - 1 ? 1 : 0)
        }
        .foregroundColor(.white.opacity(0.8))
        .padding(.horizontal, 40)
    }
}

// --- ANIMATED BACKGROUND VIEW ---
struct AnimatedBackgroundView: View {
    @State private var start = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 5, paused: false)) { _ in
            ZStack {
                ForEach(0..<15) { _ in
                    Circle()
                        // UPDATED: Increased opacity for a more obvious effect
                        .foregroundColor(.f1Red.opacity(Double.random(in: 0.1...0.3)))
                        .frame(width: .random(in: 50...250), height: .random(in: 50...250))
                        .position(x: .random(in: 0...UIScreen.main.bounds.width), y: .random(in: 0...UIScreen.main.bounds.height))
                        .animation(.linear(duration: .random(in: 20...40)).repeatForever(), value: start)
                }
            }
            .onAppear {
                start = true
            }
        }
        // UPDATED: Reduced blur for sharper shapes
        .blur(radius: 50)
        .ignoresSafeArea()
    }
}

// --- HAPTICS MANAGER ---
class Haptics {
    static let shared = Haptics()
    private let lightImpact = UIImpactFeedbackGenerator(style: .light)
    private let heavyImpact = UIImpactFeedbackGenerator(style: .heavy)
    
    private init() {
        lightImpact.prepare()
        heavyImpact.prepare()
    }

    func play(_ feedback: UIImpactFeedbackGenerator.FeedbackStyle) {
        switch feedback {
        case .light:
            lightImpact.impactOccurred()
        case .heavy:
            heavyImpact.impactOccurred()
        default:
            UIImpactFeedbackGenerator(style: feedback).impactOccurred()
        }
    }
}

// A dedicated view for each race card.
struct RaceCard: View {
    let session: RaceSession

    var body: some View {
        ZStack {
            if let url = session.trackImageURL {
                CachedAsyncImage(url: url) { image in
                    image.resizable().aspectRatio(contentMode: .fill)
                } placeholder: {
                    Color.white.opacity(0.1)
                }
            }
            
            LinearGradient(gradient: Gradient(colors: [.clear, .black.opacity(0.8)]), startPoint: .center, endPoint: .bottom)
            
            VStack {
                Spacer()
                Text(session.descriptiveName)
                    .font(.headline)
                    .fontWeight(.bold)
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .padding(8)
            }
        }
        .frame(height: 160)
        .cornerRadius(20)
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(Color.white.opacity(0.2), lineWidth: 1)
        )
        .shadow(color: .f1Red.opacity(0.5), radius: 5, x: 0, y: 0)
    }
}

// A reusable view that uses our ImageLoader to display cached images.
struct CachedAsyncImage<Content: View, Placeholder: View>: View {
    @StateObject private var loader: ImageLoader
    private let content: (Image) -> Content
    private let placeholder: () -> Placeholder

    init(url: URL, @ViewBuilder content: @escaping (Image) -> Content, @ViewBuilder placeholder: @escaping () -> Placeholder) {
        _loader = StateObject(wrappedValue: ImageLoader(url: url))
        self.content = content
        self.placeholder = placeholder
    }

    var body: some View {
        Group {
            if let uiImage = loader.image {
                content(Image(uiImage: uiImage))
            } else {
                placeholder()
            }
        }
        .onAppear {
            Task {
                await loader.load()
            }
        }
    }
}
