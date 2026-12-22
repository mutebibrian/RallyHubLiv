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
        // Lists (stages, cars, times) are kept on the phone: with no signal the last good copy is used.
        do {
            let (data, value): (Data, T) = try await executeRaw(req)
            OfflineStore.shared.cache(data, for: endpoint)
            return value
        } catch let error where APIService.isOffline(error) {
            if let data = OfflineStore.shared.cached(endpoint),
               let value = try? JSONDecoder().decode(T.self, from: data) {
                return value
            }
            throw error
        }
    }

    /// No signal / server unreachable (as opposed to the server refusing a request).
    static func isOffline(_ error: Error) -> Bool {
        if let e = error as? URLError {
            switch e.code {
            case .notConnectedToInternet, .timedOut, .cannotFindHost, .cannotConnectToHost,
                 .networkConnectionLost, .dnsLookupFailed, .internationalRoamingOff,
                 .dataNotAllowed, .callIsActive, .secureConnectionFailed:
                return true
            default: return false
            }
        }
        if case APIError.invalidResponse(let code) = error, code >= 500 || code == 0 { return true }
        return false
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
        try await executeRaw(req).1
    }

    private func executeRaw<T: Decodable>(_ req: URLRequest) async throws -> (Data, T) {
        let sent = Date()
        let data: Data, response: URLResponse
        do {
            (data, response) = try await session.data(for: req)
        } catch {
            if APIService.isOffline(error) { await MainActor.run { Connectivity.shared.online = false } }
            throw error
        }
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse(0) }
        TimeSync.shared.onResponse(dateHeader: http.value(forHTTPHeaderField: "Date"), sent: sent, received: Date())
        let reachable = http.statusCode < 500
        await MainActor.run { Connectivity.shared.online = reachable }
        if http.statusCode == 401 { throw APIError.unauthorized }
        if http.statusCode >= 400 {
            let msg = String(data: data, encoding: .utf8) ?? "Unknown error"
            throw APIError.invalidResponse(http.statusCode)
        }
        do {
            return (data, try JSONDecoder().decode(T.self, from: data))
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

    /// Sends a time captured on the phone (possibly while offline): the tap moment goes along
    /// as server-local start_time / finish_time and as client_time_ms.
    func recordCaptured(_ p: PendingTime, delayed: Bool) async throws -> (RecordStartResponse?, RecordFFResponse?) {
        let at = TimeSync.shared.formatServer(p.capturedAt)
        var body: [String: Any] = [
            "section_id": p.sectionId, "car_number": p.car,
            "client_time_ms": Int64(p.capturedAt.timeIntervalSince1970 * 1000)
        ]
        if delayed { body["recorded_offline"] = 1 }
        switch p.kind {
        case .start:
            body["start_time"] = at
            return (try await post("record_start", body: body), nil)
        case .finish, .dnf:
            body["finish_time"] = at
            body["is_dnf"] = p.kind == .dnf ? 1 : 0
            return (nil, try await post("record_ff", body: body))
        }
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
