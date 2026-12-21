import Foundation

/// Web search engine used to look up a country from the country detail card.
enum SearchEngine: String, CaseIterable, Identifiable {
    case google
    case bing
    case duckDuckGo

    static let storageKey = "searchEngine"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .google: "Google"
        case .bing: "Bing"
        case .duckDuckGo: "DuckDuckGo"
        }
    }

    func searchURL(for query: String) -> URL? {
        let baseURLString: String
        switch self {
        case .google: baseURLString = "https://www.google.com/search"
        case .bing: baseURLString = "https://www.bing.com/search"
        case .duckDuckGo: baseURLString = "https://duckduckgo.com/"
        }
        guard var components = URLComponents(string: baseURLString) else { return nil }
        components.queryItems = [URLQueryItem(name: "q", value: query)]
        return components.url
    }
}
