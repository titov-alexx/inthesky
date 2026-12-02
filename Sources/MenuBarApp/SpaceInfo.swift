import Foundation

/// Photo and short description of a satellite, from the Wikipedia page summary API.
struct SpaceInfo: Sendable {
    let image: URL?
    let text: String?
    let page: URL?
}

actor SpaceInfoService {
    static let shared = SpaceInfoService()
    private var cache: [String: SpaceInfo] = [:]

    private struct Summary: Decodable {
        struct Image: Decodable { let source: String }
        struct Pages: Decodable { struct Desktop: Decodable { let page: String }; let desktop: Desktop }
        let extract: String?
        let thumbnail: Image?
        let originalimage: Image?
        let content_urls: Pages?
    }

    func info(for title: String) async -> SpaceInfo? {
        if let c = cache[title] { return c }
        guard let url = URL(string: "https://en.wikipedia.org/api/rest_v1/page/summary/\(title)") else { return nil }
        var req = URLRequest(url: url, timeoutInterval: 10)
        req.setValue(AppInfo.userAgent("personal hobby project"), forHTTPHeaderField: "User-Agent")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let s = try? JSONDecoder().decode(Summary.self, from: data) else { return nil }
        // Prefer the thumbnail: the original of these photos can be many megabytes.
        let info = SpaceInfo(image: (s.thumbnail?.source ?? s.originalimage?.source).flatMap(URL.init(string:)),
                             text: s.extract,
                             page: s.content_urls.flatMap { URL(string: $0.desktop.page) })
        cache[title] = info
        return info
    }
}
