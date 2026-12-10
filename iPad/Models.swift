import CryptoKit
import Foundation
import Security
import UIKit

/// A Hue scene that exists only as data, until the iPad can reach the bridge and create it.
struct LightDesign: Codable, Hashable {
    struct Action: Codable, Hashable {
        var lightId: String
        var on: Bool
        var brightness: Double?
        var x: Double?
        var y: Double?
    }

    var name: String
    var groupId: String
    var groupType: String
    var actions: [Action]
}

struct SpotifyMusic: Codable, Hashable {
    var uri: String
    var name: String?
    var shuffle = true
    /// nil leaves the volume as it is.
    var volume: Int?
}

/// A YouTube video that the Mac player plays in a loop until the next scene.
struct YouTubeClip: Codable, Hashable {
    var videoId: String
    var title: String?
    var volume = 100

    /// Accepts a bare 11-character id or any common YouTube link.
    static func videoID(from text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        func valid(_ candidate: String?) -> String? {
            guard let candidate, candidate.count == 11,
                  candidate.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }) else { return nil }
            return candidate
        }
        if let id = valid(trimmed) { return id }
        guard let url = URL(string: trimmed.contains("://") ? trimmed : "https://\(trimmed)"),
              let host = url.host?.lowercased() else { return nil }
        if host == "youtu.be" { return valid(url.pathComponents.dropFirst().first) }
        guard host == "youtube.com" || host.hasSuffix(".youtube.com") else { return nil }
        let parts = Array(url.pathComponents.dropFirst())
        if parts.first == "watch" {
            return valid(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "v" }?.value)
        }
        if parts.count >= 2, ["embed", "shorts", "live", "v"].contains(parts[0]) { return valid(parts[1]) }
        return nil
    }
}

/// The music slot. Each scene uses one source.
enum MusicSlot: Codable, Hashable {
    case spotify(SpotifyMusic)
    case youtube(YouTubeClip)
}

/// What the projector shows. A YouTube video type comes next.
enum WallSlot: Codable, Hashable {
    case image(hash: String)
}

struct Preset: Codable, Identifiable, Hashable {
    var id = UUID().uuidString
    var name: String
    var locationId: String?
    var order: Int?
    var hueSceneID: String?
    var hueDynamic = false
    var lightDesign: LightDesign?
    /// nil keeps whatever music is playing.
    var music: MusicSlot?
    /// nil stops the previous scene's effect.
    var effect: YouTubeClip?
    var wall: WallSlot?
    var fadeSeconds: Double = 2

    var imageHash: String? {
        get { if case .image(let hash) = wall { hash } else { nil } }
        set { wall = newValue.map { .image(hash: $0) } }
    }
}

enum Channel: String, CaseIterable, Identifiable {
    case hue = "Hue", music = "Music", effect = "Effect", wall = "Wall"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .hue: "lightbulb.fill"
        case .music: "music.note"
        case .effect: "cloud.bolt.fill"
        case .wall: "tv.fill"
        }
    }
}

enum ChannelStatus: Equatable {
    case idle, working, skipped
    case ok(Int)
    case failed(String)
}

struct LogEntry: Identifiable {
    let id = UUID()
    let date = Date()
    let channel: String
    let text: String
}

struct AppError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

enum Keychain {
    private static func query(_ key: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "miragearcane",
         kSecAttrAccount as String: key]
    }

    static func set(_ value: String?, for key: String) {
        SecItemDelete(query(key) as CFDictionary)
        guard let value else { return }
        var item = query(key)
        item[kSecValueData as String] = Data(value.utf8)
        SecItemAdd(item as CFDictionary, nil)
    }

    static func get(_ key: String) -> String? {
        var item = query(key)
        item[kSecReturnData as String] = true
        var result: AnyObject?
        guard SecItemCopyMatching(item as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
}

/// Presets as JSON and images as content-addressed JPEGs in Documents.
enum Store {
    private static let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    /// v2 has scene slots. The cloud refills it, so an old v1 file is ignored.
    private static let presetsFile = documents.appendingPathComponent("presets-v2.json")
    private static let imageDirectory: URL = {
        let url = documents.appendingPathComponent("images", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()

    static func loadPresets() -> [Preset]? {
        guard let data = try? Data(contentsOf: presetsFile) else { return nil }
        return try? JSONDecoder().decode([Preset].self, from: data)
    }

    static func save(_ presets: [Preset]) {
        guard let data = try? JSONEncoder().encode(presets) else { return }
        try? data.write(to: presetsFile, options: .atomic)
    }

    static func imageData(_ hash: String) -> Data? {
        guard Link.isValidHash(hash) else { return nil }
        return try? Data(contentsOf: imageDirectory.appendingPathComponent("\(hash).jpg"))
    }

    static func write(_ data: Data, hash: String) {
        guard Link.isValidHash(hash) else { return }
        try? data.write(to: imageDirectory.appendingPathComponent("\(hash).jpg"), options: .atomic)
    }

    static func image(_ hash: String) -> UIImage? {
        imageData(hash).flatMap(UIImage.init(data:))
    }

    /// Fits the image inside 4K, stores it, and returns its hash.
    static func importImage(_ source: UIImage) -> String? {
        let longest = max(source.size.width, source.size.height)
        let scale = min(1, 3840 / longest)
        let size = CGSize(width: source.size.width * scale, height: source.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            source.draw(in: CGRect(origin: .zero, size: size))
        }
        guard let jpeg = resized.jpegData(compressionQuality: 0.88) else { return nil }
        let hash = SHA256.hash(data: jpeg).map { String(format: "%02x", $0) }.joined()
        try? jpeg.write(to: imageDirectory.appendingPathComponent("\(hash).jpg"), options: .atomic)
        return hash
    }
}
