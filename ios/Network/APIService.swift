import Foundation

// Change this to your server address
let BASE_URL = "http://104.236.102.47/rally_hub_live.php"

enum APIError: LocalizedError {
    case invalidURL
    case invalidResponse(Int)
    case unauthorized
    case decodingError(String)
    case serverError(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL:            return "Invalid server URL"
        case .invalidResponse(let c): return "Server returned \(c)"
        case .unauthorized:          return "Not authenticated"
        case .decodingError(let m):  return "Decode error: \(m)"
        case .serverError(let m):    return m
        }
    }
}

final class APIService {
    static let shared = APIService()

    private let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.httpCookieStorage   = .shared
        config.httpCookieAcceptPolicy = .always
        config.timeoutIntervalForRequest  = 10
        config.timeoutIntervalForResource = 15
        return URLSession(configuration: config)
    }()

    // MARK: - Core fetch
    func get<T: Decodable>(_ endpoint: String) async throws -> T {
        let url = try makeURL(endpoint)
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        return try await execute(req)
    }

    func post<T: Decodable>(_ endpoint: String, body: [String: Any]) async throws -> T {
        let url = try makeURL(endpoint)
        var req = URLRequest(url: url)
        req.httpMethod  = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody    = try JSONSerialization.data(withJSONObject: body)
        return try await execute(req)
    }

    // MARK: - Private
    private func makeURL(_ endpoint: String) throws -> URL {
        let raw = "\(BASE_URL)?api=\(endpoint)"
        guard let url = URL(string: raw) else { throw APIError.invalidURL }
        return url
    }

    private func execute<T: Decodable>(_ req: URLRequest) async throws -> T {
        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse(0) }
        if http.statusCode == 401 { throw APIError.unauthorized }
        if http.statusCode >= 400 {
            let msg = String(data: data, encoding: .utf8) ?? "Unknown error"
            throw APIError.invalidResponse(http.statusCode)
        }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw APIError.decodingError(error.localizedDescription)
        }
    }
}

// MARK: - Convenience wrappers
extension APIService {

    // Auth
    func loginMarshal(username: String, password: String) async throws -> LoginResponse {
        try await post("login", body: ["type": "marshal", "username": username, "password": password])
    }

    func loginDriver(car: String, pin: String) async throws -> LoginResponse {
        try await post("login", body: ["type": "driver", "car_number": car, "pin": pin])
    }

    func logout() async throws -> LogoutResponse {
        try await post("logout", body: [:])
    }

    // Sections
    func sections() async throws -> SectionsResponse {
        try await get("sections")
    }

    func allSections() async throws -> SectionsResponse {
        try await get("all_sections")
    }

    func addSection(code: String, name: String, distance: Double, minTime: Int, leg: Int) async throws -> GenericOK {
        try await post("add_section", body: [
            "code": code, "name": name, "distance": distance,
            "min_time": minTime, "leg": leg
        ])
    }

    func setSectionStatus(id: Int, status: String) async throws -> StatusResponse {
        try await post("set_section_status", body: ["id": id, "status": status])
    }

    // Times
    func recordStart(sectionId: Int, car: String) async throws -> RecordStartResponse {
        try await post("record_start", body: ["section_id": sectionId, "car_number": car])
    }

    func recordFF(sectionId: Int, car: String, isDnf: Bool = false) async throws -> RecordFFResponse {
        try await post("record_ff", body: ["section_id": sectionId, "car_number": car, "is_dnf": isDnf ? 1 : 0])
    }

    func recentTimes(sectionId: Int? = nil) async throws -> TimesResponse {
        let ep = sectionId != nil ? "recent_times&section_id=\(sectionId!)" : "recent_times"
        return try await get(ep)
    }

    // Alerts
    func alerts(since: Int) async throws -> AlertsResponse {
        try await get("alerts&since=\(since)")
    }

    func ackAlert(id: Int) async throws -> AckResponse {
        try await post("ack_alert", body: ["id": id])
    }

    // Driver
    func driverResults() async throws -> DriverResultsResponse {
        try await get("driver_results")
    }

    func driverLatest(since: Int) async throws -> DriverLatestResponse {
        try await get("driver_latest&since=\(since)")
    }

    // Comms
    func comms(since: Int, car: String) async throws -> CommsResponse {
        try await get("comms&since=\(since)")
    }

    func sendComm(message: String, target: String, targetCar: String?, priority: String) async throws -> GenericOK {
        var body: [String: Any] = ["message": message, "target": target, "priority": priority]
        if let tc = targetCar { body["target_car"] = tc }
        return try await post("send_comm", body: body)
    }

    // Admin
    func listPins() async throws -> PinsResponse {
        try await get("list_pins")
    }

    func generatePins(drivers: [[String: String]]) async throws -> PinsResponse {
        try await post("generate_pins", body: ["drivers": drivers])
    }

    func addMarshal(name: String, username: String, password: String, role: String, cp: String) async throws -> GenericOK {
        try await post("add_marshal", body: [
            "name": name, "username": username,
            "password": password, "role": role, "cp": cp
        ])
    }

    // All registered cars (start marshal view — with optional "already started" flag)
    func allCars(sectionId: Int) async throws -> CarListResponse {
        try await get("get_all_cars&section_id=\(sectionId)")
    }

    // Cars that have been started (finish marshal view)
    func startedCars(sectionId: Int) async throws -> CarListResponse {
        try await get("get_started_cars&section_id=\(sectionId)")
    }

    // Start marshal records actual departure for a car
    /// Replaces a car's start time on this section ("HH:mm:ss"), e.g. after a cancelled start.
    func setStartTime(sectionId: Int, car: String, startTime: String) async throws -> RecordStartResponse {
        try await post("set_admin_start_time", body: ["section_id": sectionId, "car_number": car, "start_time": startTime])
    }

    func recordActualStart(sectionId: Int, car: String) async throws -> RecordStartResponse {
        try await post("record_start", body: ["section_id": sectionId, "car_number": car])
    }

    // Start times (admin-entered scheduled departures)
    func sectionStarts(sectionId: Int) async throws -> SectionStartsResponse {
        try await get("get_section_starts&section_id=\(sectionId)")
    }

    // Events
    func listEvents() async throws -> ListEventsResponse {
        try await get("list_events")
    }

    func setActiveEvent(eventId: Int) async throws -> SetActiveEventResponse {
        try await post("set_active_event", body: ["event_id": eventId])
    }
}
