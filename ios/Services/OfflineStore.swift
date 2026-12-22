import Foundation

/// A time the marshal captured on the phone, waiting to reach the server.
struct PendingTime: Codable, Identifiable, Equatable {
    enum Kind: String, Codable { case start, finish, dnf }
    enum State: String, Codable {
        case pending   // not on the server yet
        case error     // server refused it; retried, marshal can remove it
        case check     // on the server, but the time there needs checking
    }
    var id = UUID().uuidString
    let kind: Kind
    let sectionId: Int
    let sectionCode: String
    let car: String
    let capturedAt: Date       // server-clock moment of the tap
    var state: State = .pending
    var note: String? = nil
    var attempts = 0

    var isWaiting: Bool { state != .check }
    var kindLabel: String {
        switch kind { case .start: return "START"; case .finish: return "FINISH"; case .dnf: return "DNF" }
    }
}

/// Everything the marshal app keeps on the phone so it works with no signal: the outbox
/// of captured times and the last good reply of each server list (stages, cars, times).
/// Stored in Application Support, so it survives the app being closed.
final class OfflineStore {
    static let shared = OfflineStore()
    private let dir: URL
    private let lock = NSLock()

    private init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        dir = base.appendingPathComponent("offline", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    private var outboxURL: URL { dir.appendingPathComponent("outbox.json") }

    func outbox() -> [PendingTime] {
        lock.withLock {
            guard let d = try? Data(contentsOf: outboxURL) else { return [] }
            return (try? JSONDecoder().decode([PendingTime].self, from: d)) ?? []
        }
    }

    func saveOutbox(_ items: [PendingTime]) {
        lock.withLock {
            if let d = try? JSONEncoder().encode(items) { try? d.write(to: outboxURL, options: .atomic) }
        }
    }

    private func cacheURL(_ key: String) -> URL {
        let safe = key.map { $0.isLetter || $0.isNumber ? String($0) : "_" }.joined()
        return dir.appendingPathComponent("cache_\(safe).json")
    }

    func cache(_ data: Data, for key: String) {
        lock.withLock { try? data.write(to: cacheURL(key), options: .atomic) }
    }

    func cached(_ key: String) -> Data? {
        lock.withLock { try? Data(contentsOf: cacheURL(key)) }
    }
}
