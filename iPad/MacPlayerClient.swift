import Foundation
import Network
import Observation

extension YouTubeClip {
    /// YouTube's public oEmbed endpoint gives the title without an API key. It fails for private or missing videos.
    static func title(of videoId: String) async -> String? {
        var components = URLComponents(string: "https://www.youtube.com/oembed")!
        components.queryItems = [URLQueryItem(name: "url", value: "https://www.youtube.com/watch?v=\(videoId)"),
                                 URLQueryItem(name: "format", value: "json")]
        struct Reply: Decodable { let title: String }
        guard let (data, response) = try? await URLSession.shared.data(for: URLRequest(url: components.url!, timeoutInterval: 5)),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return (try? JSONDecoder().decode(Reply.self, from: data))?.title
    }
}

/// Talks to the Mac player (`mac-player/`), which plays YouTube in the Mac browser
/// where the user is signed in. The Mac announces itself with Bonjour.
@MainActor
@Observable
final class MacPlayerClient {
    enum Slot: String { case music, effect }

    struct Status: Decodable {
        let page: Bool
        let unlocked: Bool
    }

    static let serviceType = "_mirage-player._tcp"

    private(set) var address: String?
    var key: String? = Keychain.get("macplayer.key") {
        didSet { Keychain.set(key, for: "macplayer.key") }
    }
    var log: (String) -> Void = { _ in }

    private var browser: NWBrowser?

    var isFound: Bool { address != nil }

    func start() {
        guard browser == nil else { return }
        let browser = NWBrowser(for: .bonjourWithTXTRecord(type: Self.serviceType, domain: nil), using: .tcp)
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            let found = results.lazy.compactMap { result -> String? in
                guard case .bonjour(let txt) = result.metadata, let host = txt["host"], let port = txt["port"],
                      host.hasSuffix(".local"), Int(port) != nil else { return nil }
                return "\(host):\(port)"
            }.first
            MainActor.assumeIsolated {
                guard let self, self.address != found else { return }
                self.address = found
                self.log(found.map { "Found the Mac player at \($0)" } ?? "Mac player gone")
            }
        }
        browser.start(queue: .main)
        self.browser = browser
    }

    func play(_ slot: Slot, _ clip: YouTubeClip) async throws {
        try await send("PUT", "/api/slots/\(slot.rawValue)", json: ["videoId": clip.videoId, "volume": clip.volume])
    }

    func stop(_ slot: Slot) async throws {
        try await send("DELETE", "/api/slots/\(slot.rawValue)")
    }

    func status() async throws -> Status {
        try JSONDecoder().decode(Status.self, from: try await send("GET", "/api/status"))
    }

    @discardableResult
    private func send(_ method: String, _ path: String, json: [String: Any]? = nil) async throws -> Data {
        guard let address, let url = URL(string: "http://\(address)\(path)") else {
            throw AppError("The Mac player is not running. Start it on the Mac with: pnpm --dir mac-player start")
        }
        guard let key, !key.isEmpty else { throw AppError("Enter the Mac player key in Setup.") }
        // A play waits until the video really plays, which can take several seconds.
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.httpMethod = method
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        if let json {
            request.httpBody = try JSONSerialization.data(withJSONObject: json)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            struct Failure: Decodable { let error: String }
            let message = (try? JSONDecoder().decode(Failure.self, from: data))?.error ?? "HTTP \(status)"
            throw AppError(message)
        }
        return data
    }
}
