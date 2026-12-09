import Foundation

extension URL {
    /// A URL on the test host, built from components so the tests don't repeat a literal address
    static func test(path: String) throws -> URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "hedvig.com"
        components.path = path.hasPrefix("/") ? path : "/" + path
        guard let url = components.url else { throw URLError(.badURL) }
        return url
    }
}
