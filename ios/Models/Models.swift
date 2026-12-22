import Foundation

// MARK: - Auth
struct LoginResponse: Decodable {
    let ok: Bool?
    let error: String?
    let user: UserInfo?
}

struct LogoutResponse: Decodable {
    let ok: Bool?
}

struct UserInfo: Decodable {
    let id: Int?
    let name: String
    let role: String
    let type: String
    let car: String?
    let cp: String?       // checkpoint_type for marshals
    let co: String?       // co-driver name
    let carClass: String? // car class

    enum CodingKeys: String, CodingKey {
        case id, name, role, type, car, cp, co
        case carClass = "class"
    }
}

// MARK: - Sections
struct Section: Decodable, Identifiable, Hashable {
    let id: Int
    let sectionCode: String
    let sectionName: String
    let distanceKm: String
    let minTimeSeconds: Int
    let status: String
    let leg: Int?

    enum CodingKeys: String, CodingKey {
        case id
        case sectionCode     = "section_code"
        case sectionName     = "section_name"
        case distanceKm      = "distance_km"
        case minTimeSeconds  = "min_time_seconds"
        case status, leg
    }
}

struct SectionsResponse: Decodable {
    let sections: [Section]?
    let error: String?
}

// MARK: - Times
struct RecordStartResponse: Decodable {
    let ok: Bool?
    let error: String?
    let car: String?
    let startTime: String?
    enum CodingKeys: String, CodingKey {
        case ok, error, car
        case startTime = "start_time"
    }
}

struct RecordFFResponse: Decodable {
    let ok: Bool?
    let error: String?
    let car: String?
    let elapsedFmt: String?
    let elapsedSeconds: Double?
    let isJumpStart: Bool?
    let isDnf: Bool?
    let alert: String?

    enum CodingKeys: String, CodingKey {
        case ok, error, car, alert
        case elapsedFmt     = "elapsed_fmt"
        case elapsedSeconds = "elapsed"
        case isJumpStart    = "is_jump_start"
        case isDnf          = "is_dnf"
    }
}

struct FFTime: Decodable, Identifiable {
    let id: Int
    let carNumber: String
    let sectionCode: String?
    let sectionName: String?
    let elapsedSeconds: String?
    let isJumpStart: IntBool
    let isDnf: IntBool
    let status: String?
    let secStatus: String?
    let distanceKm: String?
    let marshalName: String?
    let driverName: String?
    let startTime: String?
    let finishTime: String?
    let ffTime: String?

    enum CodingKeys: String, CodingKey {
        case id
        case driverName    = "driver_name"
        case startTime     = "start_time"
        case finishTime    = "finish_time"
        case ffTime        = "ff_time"
        case carNumber     = "car_number"
        case sectionCode   = "section_code"
        case sectionName   = "section_name"
        case elapsedSeconds = "elapsed_seconds"
        case isJumpStart   = "is_jump_start"
        case isDnf         = "is_dnf"
        case status
        case secStatus     = "sec_status"
        case distanceKm    = "distance_km"
        case marshalName   = "marshal_name"
    }
}

struct TimesResponse: Decodable {
    let times: [FFTime]?
    let error: String?
}

// MARK: - Alerts
struct AlertItem: Decodable, Identifiable {
    let id: Int
    let alertType: String
    let carNumber: String?
    let message: String
    let isAcknowledged: IntBool
    let createdAt: String

    enum CodingKeys: String, CodingKey {
        case id
        case alertType       = "alert_type"
        case carNumber       = "car_number"
        case message
        case isAcknowledged  = "is_acknowledged"
        case createdAt       = "created_at"
    }
}

struct AlertsResponse: Decodable {
    let alerts: [AlertItem]?
    let error: String?
}

struct AckResponse: Decodable {
    let ok: Bool?
}

// MARK: - Driver
struct DriverResultsResponse: Decodable {
    let results: [FFTime]?
    let car: String?
    let error: String?
}

struct DriverLatestResponse: Decodable {
    let result: FFTime?
    let error: String?
}

// MARK: - Comms
struct Comm: Decodable, Identifiable {
    let id: Int
    let senderName: String
    let message: String
    let priority: String
    let createdAt: String

    enum CodingKeys: String, CodingKey {
        case id
        case senderName = "sender_name"
        case message, priority
        case createdAt  = "created_at"
    }
}

struct CommsResponse: Decodable {
    let comms: [Comm]?
    let error: String?
}

// MARK: - Admin
struct DriverPin: Decodable, Identifiable {
    let carNumber: String
    let driverName: String
    let coDriverName: String?
    let carClass: String?
    let pin: String
    let isActive: IntBool?

    var id: String { carNumber }

    enum CodingKeys: String, CodingKey {
        case carNumber    = "car_number"
        case driverName   = "driver_name"
        case coDriverName = "co_driver_name"
        case carClass     = "car_class"
        case pin
        case isActive     = "is_active"
    }
}

struct PinsResponse: Decodable {
    let pins: [DriverPin]?
    let ok: Bool?
    let logins: [DriverPin]?
    let error: String?
}

struct GenericOK: Decodable {
    let ok: Bool?
    let id: Int?
    let error: String?
}

// MARK: - Events
struct EventItem: Decodable, Identifiable {
    let id: Int
    let eventName: String
    let status: String

    enum CodingKeys: String, CodingKey {
        case id
        case eventName = "event_name"
        case status
    }
}

struct ListEventsResponse: Decodable {
    let events: [EventItem]?
    let error: String?
}

struct SetActiveEventResponse: Decodable {
    let ok: Bool?
    let event: String?
    let sectionsSync: Int?
    let error: String?

    enum CodingKeys: String, CodingKey {
        case ok, event, error
        case sectionsSync = "sections_synced"
    }
}

// MARK: - Car entry (registered competitor)
struct CarEntry: Decodable, Identifiable {
    let carNumber: String
    let driverName: String?
    let coDriverName: String?
    let carClass: String?
    let startTime: String?   // nil = not yet started
    let ffId: Int?           // nil = not yet finished
    let elapsedSeconds: String?
    let isDnf: IntBool?

    var id: String { carNumber }
    var isOfflineEntry: Bool { ffId == -1 }

    /// Copy with times captured on this phone (not yet on the server) laid on top.
    func applying(_ pending: [PendingTime]) -> CarEntry {
        var start = startTime, ff = ffId, elapsed = elapsedSeconds, dnf = isDnf
        for p in pending.sorted(by: { $0.capturedAt < $1.capturedAt }) {
            switch p.kind {
            case .start:
                if start == nil { start = TimeSync.shared.formatServer(p.capturedAt) }
            case .finish:
                if ff == nil {
                    ff = -1
                    if let st = TimeSync.shared.parseServer(start) {
                        elapsed = String(format: "%.2f", p.capturedAt.timeIntervalSince(st))
                    }
                }
            case .dnf:
                if ff == nil { ff = -1; dnf = IntBool(true) }
            }
        }
        return CarEntry(carNumber: carNumber, driverName: driverName, coDriverName: coDriverName,
                        carClass: carClass, startTime: start, ffId: ff, elapsedSeconds: elapsed, isDnf: dnf)
    }
    var hasStarted: Bool { startTime != nil }
    var hasFinished: Bool { ffId != nil }

    var startTimeShort: String {
        guard let s = startTime else { return "" }
        let parts = s.split(separator: " ")
        guard parts.count >= 2 else { return s }
        return String(parts[1].prefix(8))
    }

    enum CodingKeys: String, CodingKey {
        case carNumber    = "car_number"
        case driverName   = "driver_name"
        case coDriverName = "co_driver_name"
        case carClass     = "car_class"
        case startTime    = "start_time"
        case ffId         = "ff_id"
        case elapsedSeconds = "elapsed_seconds"
        case isDnf        = "is_dnf"
    }
}

struct CarListResponse: Decodable {
    let cars: [CarEntry]?
    let sectionId: Int?
    let error: String?
    enum CodingKeys: String, CodingKey {
        case cars
        case sectionId = "section_id"
        case error
    }
}

// MARK: - Section start times (admin-scheduled departures)
struct SectionStart: Decodable, Identifiable {
    let carNumber: String
    let startTime: String
    let driverName: String?
    let coDriverName: String?
    let carClass: String?

    var id: String { carNumber }

    /// Returns just the HH:MM:SS portion of the stored datetime string
    var startTimeShort: String {
        // stored as "YYYY-MM-DD HH:MM:SS.mmm"
        let parts = startTime.split(separator: " ")
        guard parts.count >= 2 else { return startTime }
        return String(parts[1].prefix(8))
    }

    enum CodingKeys: String, CodingKey {
        case carNumber    = "car_number"
        case startTime    = "start_time"
        case driverName   = "driver_name"
        case coDriverName = "co_driver_name"
        case carClass     = "car_class"
    }
}

struct SectionStartsResponse: Decodable {
    let starts: [SectionStart]?
    let sectionId: Int?
    let error: String?
    enum CodingKeys: String, CodingKey {
        case starts
        case sectionId = "section_id"
        case error
    }
}

// MARK: - Status response
struct StatusResponse: Decodable {
    let ok: Bool?
    let error: String?
}

// MARK: - Helpers
/// MySQL tinyint(1) comes as Int; decode as bool-equivalent
struct IntBool: Decodable {
    let value: Bool
    init(_ value: Bool) { self.value = value }
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let i = try? c.decode(Int.self) { value = i != 0; return }
        if let b = try? c.decode(Bool.self) { value = b; return }
        value = false
    }
}

extension IntBool: Equatable {}

// MARK: - Formatting
func formatElapsed(_ seconds: Double?) -> String {
    guard let s = seconds else { return "—" }
    let m = Int(s / 60)
    let rem = s.truncatingRemainder(dividingBy: 60)
    return String(format: "%d:%06.3f", m, rem)
}

func formatTimer(_ seconds: TimeInterval) -> String {
    let m = Int(seconds / 60)
    let rem = seconds.truncatingRemainder(dividingBy: 60)
    return String(format: "%d:%06.3f", m, rem)
}
