import Foundation
import SwiftUI
import CoreLocation

/// A COM signal from another car (or urgent message from control) shown full-screen.
struct IncomingAlert: Identifiable, Equatable {
    let id: Int
    let kind: ComSignal.Kind?        // nil = message from race control
    let car: String?
    let distanceMeters: Double?
    let text: String
    var isHazard: Bool { kind?.isHazard ?? true }
}

@MainActor
final class DriverViewModel: ObservableObject {

    @Published var sections: [Section]       = []
    @Published var results:  [FFTime]        = []
    @Published var comms:    [Comm]          = []

    // Flash overlay
    @Published var flashResult: FFTime?      = nil
    @Published var showFlash   = false

    // COM box / safety
    @Published var incomingAlert: IncomingAlert? = nil
    @Published var stageMode = false { didSet { if !stageMode { resetStopDetection() } } }
    /// Seconds left before an automatic CAR STOPPED alert is sent (nil = no countdown).
    @Published var stopCountdown: Int? = nil
    @Published var lastSent = ""

    /// This crew's next start (from a marshal's START TIME message), for the countdown.
    struct StartSlot: Equatable { let stage: String?; let start: Date }
    @Published var nextStart: StartSlot? = nil
    /// The start the crew closed the countdown for (shown once each).
    @Published var dismissedStart: Date? = nil
    func dismissCountdown() { dismissedStart = nextStart?.start }

    private var commsPrimed = false
    private var wasMovingFast = false
    private var stillSince: Date? = nil
    private var stoppedSent = false
    private var countdownTask: Task<Void, Never>?

    private var lastResultId = 0
    private var lastCommId   = 0
    private var pollTask: Task<Void, Never>?
    private var user: UserInfo?

    func configure(user: UserInfo) {
        self.user = user
    }

    // MARK: - Load
    func loadAll() async {
        async let s: () = loadSections()
        async let r: () = loadResults()
        async let c: () = loadComms()
        await s; await r; await c
    }

    func loadSections() async {
        do {
            let r = try await APIService.shared.allSections()
            sections = r.sections ?? []
        } catch {}
    }

    func loadResults() async {
        do {
            let r = try await APIService.shared.driverResults()
            results = r.results ?? []
        } catch {}
    }

    func loadComms() async {
        guard let car = user?.car else { return }
        do {
            let r = try await APIService.shared.comms(since: lastCommId, car: car)
            let new = r.comms ?? []
            // The first load is history: remember where it ends but don't alarm for it.
            let fresh = commsPrimed ? new.filter { $0.id > lastCommId } : []
            // History on the first load: still pick up a start time that is yet to come.
            if !commsPrimed { for c in new.sorted(by: { $0.id < $1.id }) { _ = readStartTime(c) } }
            for c in new where c.id > lastCommId { lastCommId = c.id }
            commsPrimed = true
            if !new.isEmpty { comms = new }
            for c in fresh.sorted(by: { $0.id < $1.id }) { handleIncoming(c) }
        } catch {}
    }

    // MARK: - Polling for flash
    func pollLatest() async {
        do {
            let r = try await APIService.shared.driverLatest(since: lastResultId)
            if let res = r.result, res.id > lastResultId {
                lastResultId = res.id
                triggerFlash(res)
                await loadResults()
            }
        } catch {}
    }

    // MARK: - Flash
    private func triggerFlash(_ result: FFTime) {
        stageMode = false   // stage finished: stop stopped-car detection
        flashResult = result
        withAnimation(.easeInOut(duration: 0.4)) { showFlash = true }
        Task {
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            await dismissFlash()
        }
    }

    func dismissFlash() async {
        withAnimation(.easeInOut(duration: 0.3)) { showFlash = false }
        try? await Task.sleep(nanoseconds: 400_000_000)
        flashResult = nil
    }

    // MARK: - Polling lifecycle
    func startPolling() {
        pollTask = Task {
            await loadAll()
            while !Task.isCancelled {
                await pollLatest()
                await loadSections()
                await loadComms()
                try? await Task.sleep(nanoseconds: 2_000_000_000)
            }
        }
    }

    func stopPolling() {
        pollTask?.cancel()
        pollTask = nil
    }

    // MARK: - COM box: sending

    var myCar: String? { user?.car }

    /// Sends a COM signal with this car's number and GPS position to control and all drivers.
    @discardableResult
    func sendSignal(_ kind: ComSignal.Kind) async -> Bool {
        let signal = ComSignal(kind: kind, car: user?.car,
                               coordinate: LocationService.shared.location?.coordinate)
        do {
            let r = try await APIService.shared.sendComm(message: signal.messageText, target: "all",
                                                         targetCar: nil, priority: kind.priority)
            let ok = r.ok != false && r.error == nil
            lastSent = ok ? "\(kind.headline) sent" : "Not sent: \(r.error ?? "server error")"
            return ok
        } catch {
            lastSent = "Not sent: \(error.localizedDescription)"
            return false
        }
    }

    // MARK: - COM box: receiving

    /// Alert distance for signals from other cars.
    static let alertRadius: Double = 500

    private func handleIncoming(_ c: Comm) {
        if readStartTime(c) && c.priority != "urgent" { AlarmPlayer.shared.chirp(); return }
        if let sig = ComSignal.parse(c.message) {
            if let car = sig.car, car == user?.car { return }   // our own signal

            var distance: Double? = nil
            var relevant = true
            if let me = LocationService.shared.location, let pos = sig.coordinate {
                let d = me.distance(from: CLLocation(latitude: pos.latitude, longitude: pos.longitude))
                distance = d
                let ahead = isAhead(of: me, target: pos)
                switch sig.kind {
                case .sos, .danger, .stopped: relevant = d <= Self.alertRadius && ahead   // hazard in front of us
                case .overtake:               relevant = d <= Self.alertRadius && !ahead  // car behind wants to pass
                case .ok:                     relevant = d <= Self.alertRadius || incomingAlert?.car == sig.car
                }
            }
            guard relevant else { return }
            present(IncomingAlert(id: c.id, kind: sig.kind, car: sig.car, distanceMeters: distance, text: c.message))
        } else if c.priority == "urgent" {
            present(IncomingAlert(id: c.id, kind: nil, car: nil, distanceMeters: nil, text: c.message))
        }
    }

    /// "SS1A START TIME 09:02:00 · Car #3" or "... Your NEW start time is 09:05:00. Car #3":
    /// sets `nextStart`. Returns true for any start-time message (even one for another car).
    private func readStartTime(_ c: Comm) -> Bool {
        let text = c.message
        func groups(_ pattern: String) -> [String]? {
            guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
                  let m = re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
            return (1..<m.numberOfRanges).compactMap { Range(m.range(at: $0), in: text).map { String(text[$0]) } }
        }
        guard let t = groups(#"start time(?:\s+is)?\s+(\d{1,2}):(\d{2}):(\d{2})"#), t.count == 3,
              let h = Int(t[0]) else { return false }
        if let car = groups(#"car\s*#\s*([A-Za-z0-9]+)"#)?.first, let mine = user?.car,
           car.caseInsensitiveCompare(mine) != .orderedSame { return true }
        let now = TimeSync.shared.now()
        let day = String(TimeSync.shared.formatServer(now, fraction: false).prefix(10))
        guard let start = TimeSync.shared.parseServer(String(format: "%@ %02d:%@:%@", day, h, t[1], t[2])) else { return true }
        if start < now.addingTimeInterval(-5) { return true }        // already gone
        let stage = groups(#"^\s*([A-Za-z]{1,3}\d+[A-Za-z]?)\b"#)?.first?.uppercased()
        nextStart = StartSlot(stage: stage, start: start)
        return true
    }

    /// True when `target` is roughly in front of us (within ±90° of our direction of travel).
    /// Without a heading (stationary) we can't tell, so treat it as ahead.
    private func isAhead(of me: CLLocation, target: CLLocationCoordinate2D) -> Bool {
        guard me.course >= 0, me.speed > 2 else { return true }
        return headingDifference(me.course, bearingDegrees(from: me.coordinate, to: target)) <= 90
    }

    private func present(_ alert: IncomingAlert) {
        if alert.kind == .ok {
            // All clear from the car we were warned about: replace the warning and stop the alarm.
            AlarmPlayer.shared.stop()
            AlarmPlayer.shared.chirp()
            incomingAlert = alert
            return
        }
        incomingAlert = alert
        if alert.isHazard {
            AlarmPlayer.shared.start(title: alertTitle(alert), body: alert.text)
        } else {
            AlarmPlayer.shared.chirp()
        }
    }

    func acknowledgeAlert() {
        AlarmPlayer.shared.stop()
        incomingAlert = nil
    }

    func alertTitle(_ a: IncomingAlert) -> String {
        let car = a.car.map { "CAR #\($0) " } ?? ""
        switch a.kind {
        case .sos:      return "\(car)SOS"
        case .danger:   return "\(car)DANGER AHEAD"
        case .stopped:  return "\(car)STOPPED AHEAD"
        case .overtake: return "\(car)WANTS TO OVERTAKE"
        case .ok:       return "\(car)ALL CLEAR"
        case nil:       return "RACE CONTROL"
        }
    }

    // MARK: - Stopped-car detection (stage mode only)

    /// Fed by LocationService on every GPS fix.
    func handleLocation(_ l: CLLocation) {
        guard stageMode, l.speed >= 0 else { return }
        let kmh = l.speed * 3.6

        if kmh > 25 {
            wasMovingFast = true
            stillSince = nil
            if stopCountdown != nil { cancelStopCountdown() }
            if stoppedSent {
                // Moving again after a stop alert: tell the cars behind it's clear.
                stoppedSent = false
                Task { await sendSignal(.ok) }
            }
            return
        }
        guard wasMovingFast, !stoppedSent, stopCountdown == nil else { return }
        if kmh < 3 {
            if let since = stillSince {
                if l.timestamp.timeIntervalSince(since) >= 15 { beginStopCountdown() }
            } else {
                stillSince = l.timestamp
            }
        } else {
            stillSince = nil
        }
    }

    private func beginStopCountdown() {
        stopCountdown = 10
        AlarmPlayer.shared.chirp()
        countdownTask = Task { [weak self] in
            while let self, let left = self.stopCountdown, left > 0 {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled { return }
                self.stopCountdown = left - 1
                AlarmPlayer.shared.chirp()
            }
            guard let self, !Task.isCancelled else { return }
            self.stopCountdown = nil
            self.stoppedSent = true
            await self.sendSignal(.stopped)
        }
    }

    /// Driver tapped "I'm OK": no alert. Detection re-arms once the car is moving again.
    func cancelStopCountdown() {
        countdownTask?.cancel()
        countdownTask = nil
        stopCountdown = nil
        stillSince = nil
        wasMovingFast = false
    }

    /// Driver tapped "Send now" during the countdown.
    func sendStoppedNow() {
        countdownTask?.cancel()
        countdownTask = nil
        stopCountdown = nil
        stoppedSent = true
        Task { await sendSignal(.stopped) }
    }

    private func resetStopDetection() {
        countdownTask?.cancel()
        countdownTask = nil
        stopCountdown = nil
        stillSince = nil
        wasMovingFast = false
        stoppedSent = false
    }
}
