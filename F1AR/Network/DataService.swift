import SwiftUI

// MARK: - Data Models
struct RaceSession: Codable, Identifiable, Hashable {
    let session_key: Int
    let session_name: String
    let country_name: String
    let meeting_key: Int
    let date_start: String
    let location: String

    var id: Int { session_key }
    
    var descriptiveName: String {
        return "\(country_name) Grand Prix"
    }
    
    var trackImageURL: URL? {
        let formattedLocation = location.addingPercentEncoding(withAllowedCharacters: .urlHostAllowed) ?? ""
        return URL(string: "https://placehold.co/400x400/1A1A1A/FFFFFF/png?text=\(formattedLocation)")
    }
}

// MARK: - API Service
class APIService {
    private let baseURL = "https://api.openf1.org/v1"

    func fetchRaceSessions(year: Int) async throws -> [RaceSession] {
        let urlString = "\(baseURL)/sessions?session_type=Race&year=\(year)"
        guard let url = URL(string: urlString) else { throw URLError(.badURL) }
        
        let (data, response) = try await URLSession.shared.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        
        let sessions = try JSONDecoder().decode([RaceSession].self, from: data)
        return sessions
    }
}

// MARK: - View Model
@MainActor
class RaceViewModel: ObservableObject {
    // UPDATED: Stores sessions cached by year.
    @Published var sessionsByYear: [Int: [RaceSession]] = [:]
    // UPDATED: Tracks which specific year is currently loading.
    @Published var loadingYear: Int?
    @Published var errorMessage: String?

    private let apiService = APIService()

    func loadSessions(year: Int) async {
        // Don't reload if data for this year is already cached.
        if sessionsByYear[year] != nil {
            return
        }
        
        loadingYear = year
        errorMessage = nil
        
        do {
            let fetchedSessions = try await apiService.fetchRaceSessions(year: year)
            sessionsByYear[year] = fetchedSessions.sorted { $0.date_start < $1.date_start }
        } catch {
            errorMessage = "Failed to load races for \(year): \(error.localizedDescription)"
            print(error)
        }
        
        loadingYear = nil
    }
}

// MARK: - Image Caching Service
class ImageCache {
    static let shared = ImageCache()
    private let cache = NSCache<NSString, UIImage>()

    private init() {}

    func get(forKey key: String) -> UIImage? {
        return cache.object(forKey: key as NSString)
    }

    func set(forKey key: String, image: UIImage) {
        cache.setObject(image, forKey: key as NSString)
    }
}

@MainActor
class ImageLoader: ObservableObject {
    @Published var image: UIImage?
    private let url: URL

    init(url: URL) {
        self.url = url
    }

    func load() async {
        let urlString = url.absoluteString
        if let cachedImage = ImageCache.shared.get(forKey: urlString) {
            self.image = cachedImage
            return
        }

        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            if let uiImage = UIImage(data: data) {
                ImageCache.shared.set(forKey: urlString, image: uiImage)
                self.image = uiImage
            }
        } catch {
            print("Error loading image: \(error)")
        }
    }
}
