import Foundation

/// Keeps the phone's idea of "now" in step with the server clock, so a time captured
/// offline lines up with times the server stamps itself.
///
/// Every server reply carries an HTTP Date header (1 s resolution). Each reply bounds the
/// clock offset:  date - received <= offset < date + 1 s - sent.  Many replies narrow the
/// window; we use its middle. The server writes times in its own local zone, learned from
/// replies that echo a fresh server timestamp (record_start).
final class TimeSync {
    static let shared = TimeSync()

    private let lock = NSLock()
    private var lower = -Double.infinity
    private var upper = Double.infinity
    private(set) var offset: TimeInterval
    /// Server local time minus UTC, in minutes; nil until learned (phone zone is used then).
    private(set) var serverZoneMinutes: Int?

    private let defaults = UserDefaults.standard

    private init() {
        offset = defaults.double(forKey: "rhl.timeOffset")
        if defaults.object(forKey: "rhl.serverZone") != nil {
            serverZoneMinutes = defaults.integer(forKey: "rhl.serverZone")
        }
    }

    /// Server-clock "now".
    func now() -> Date { Date().addingTimeInterval(lock.withLock { offset }) }

    private static let httpDate: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "GMT")
        f.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        return f
    }()

    func onResponse(dateHeader: String?, sent: Date, received: Date) {
        guard let h = dateHeader, let date = Self.httpDate.date(from: h) else { return }
        guard received.timeIntervalSince(sent) < 5 else { return }
        let lo = date.timeIntervalSince(received)
        let hi = date.addingTimeInterval(1).timeIntervalSince(sent)
        lock.withLock {
            if lo > upper || hi < lower { lower = lo; upper = hi }   // clock changed: start again
            else { lower = max(lower, lo); upper = min(upper, hi) }
            offset = (lower + upper) / 2
        }
        defaults.set(offset, forKey: "rhl.timeOffset")
    }

    /// Learn the server's zone from a server-local timestamp taken "just now".
    func learnZone(serverLocal: String?, at serverNow: Date) {
        guard let asUTC = Self.parseLocal(serverLocal) else { return }
        let minutes = Int((asUTC.timeIntervalSince(serverNow) / 60 / 15).rounded()) * 15
        guard abs(minutes) <= 14 * 60 else { return }
        serverZoneMinutes = minutes
        defaults.set(minutes, forKey: "rhl.serverZone")
    }

    private func zoneSeconds(at date: Date) -> Int {
        if let m = serverZoneMinutes { return m * 60 }
        return TimeZone.current.secondsFromGMT(for: date)
    }

    /// Date → server-local "yyyy-MM-dd HH:mm:ss.SS" (or without fraction).
    func formatServer(_ date: Date, fraction: Bool = true) -> String {
        let shifted = date.addingTimeInterval(TimeInterval(zoneSeconds(at: date)))
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = fraction ? "yyyy-MM-dd HH:mm:ss.SSS" : "yyyy-MM-dd HH:mm:ss"
        let s = f.string(from: shifted)
        return fraction ? String(s.dropLast()) : s
    }

    /// Server-local "yyyy-MM-dd HH:mm:ss[.ff]" → Date.
    func parseServer(_ s: String?) -> Date? {
        guard let asUTC = Self.parseLocal(s) else { return nil }
        return asUTC.addingTimeInterval(-TimeInterval(zoneSeconds(at: asUTC)))
    }

    private static func parseLocal(_ s: String?) -> Date? {
        guard let s, s.count >= 19 else { return nil }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        let base = String(s.prefix(19)).replacingOccurrences(of: "T", with: " ")
        guard let d = f.date(from: base) else { return nil }
        var frac = 0.0
        if let dot = s.firstIndex(of: ".") {
            let digits = s[s.index(after: dot)...].prefix { $0.isNumber }.prefix(3)
            frac = (Double("0." + digits) ?? 0)
        }
        return d.addingTimeInterval(frac)
    }
}

/// Whether the server was reachable on the last request.
@MainActor
final class Connectivity: ObservableObject {
    static let shared = Connectivity()
    @Published var online = true
}
