import Foundation
import Combine
import SwiftUI

@MainActor
final class MarshalViewModel: ObservableObject {

    // Sections
    @Published var sections: [Section]       = []
    @Published var selectedSection: Section? = nil

    // Timer
    @Published var isTimerRunning = false
    @Published var elapsed: TimeInterval = 0
    private var timerStart: Date?
    private var timerCancellable: AnyCancellable?

    // Input
    @Published var carNumber = ""

    // Result
    @Published var resultMessage = ""
    @Published var resultIsError  = false

    // Alerts
    @Published var activeAlerts: [AlertItem] = []
    private var lastAlertId = 0

    // Recent times
    @Published var recentTimes: [FFTime] = []

    // All registered cars (start marshal sees this)
    @Published var allCars: [CarEntry] = []
    // Cars that have been started (finish marshal sees this)
    @Published var startedCars: [CarEntry] = []
    // Start times (cars with admin-scheduled departures for selected section)
    @Published var sectionStarts: [SectionStart] = []

    // Polling
    private var pollTask: Task<Void, Never>?

    // Status
    @Published var isBusy = false

    // Offline: times captured on this phone that are not (correctly) on the server yet
    @Published private(set) var outbox: [PendingTime] = OfflineStore.shared.outbox()
    @Published private(set) var syncing = false
    private var serverAllCars: [CarEntry] = []
    private var serverStartedCars: [CarEntry] = []
    private var syncRunning = false

    // MARK: - Sections
    func loadSections() async {
        do {
            let r = try await APIService.shared.sections()
            sections = r.sections ?? []
        } catch {}
    }

    // MARK: - Timer
    func startTimer() {
        guard !isTimerRunning else { return }
        isTimerRunning = true
        elapsed = 0
        timerStart = Date()
        timerCancellable = Timer.publish(every: 0.05, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                guard let self, let s = self.timerStart else { return }
                self.elapsed = -s.timeIntervalSinceNow
            }
        // Record start on server
        if let sid = selectedSection?.id, !carNumber.trimmingCharacters(in: .whitespaces).isEmpty {
            Task {
                _ = try? await APIService.shared.recordStart(
                    sectionId: sid,
                    car: carNumber.uppercased().trimmingCharacters(in: .whitespaces)
                )
            }
        }
    }

    func stopTimer() {
        isTimerRunning = false
        timerCancellable?.cancel()
        timerCancellable = nil
    }

    func resetTimer() {
        stopTimer(); elapsed = 0
    }

    // MARK: - Record FF (typed car number)
    func recordFF() async {
        let car = carNumber.uppercased().trimmingCharacters(in: .whitespaces)
        guard selectedSection != nil, !car.isEmpty else {
            setResult("Select section and enter car number", isError: true); return
        }
        stopTimer()
        isBusy = true
        await capture(.finish, car: car)
        carNumber = ""; elapsed = 0
        isBusy = false
    }

    func recordDNF() async {
        let car = carNumber.uppercased().trimmingCharacters(in: .whitespaces)
        guard selectedSection != nil, !car.isEmpty else {
            setResult("Select section and enter car number", isError: true); return
        }
        stopTimer()
        isBusy = true
        await capture(.dnf, car: car)
        carNumber = ""; elapsed = 0
        isBusy = false
    }

    // MARK: - Recent times
    func loadRecentTimes() async {
        do {
            let r = try await APIService.shared.recentTimes(sectionId: selectedSection?.id)
            recentTimes = r.times ?? []
        } catch {}
    }

    // MARK: - All registered cars (start marshal)
    func loadAllCars() async {
        guard let sid = selectedSection?.id else { allCars = []; return }
        do {
            let r = try await APIService.shared.allCars(sectionId: sid)
            if selectedSection?.id == sid { serverAllCars = r.cars ?? [] }
        } catch {}
        publishCars()
    }

    // MARK: - Started cars (finish marshal)
    func loadStartedCars() async {
        guard let sid = selectedSection?.id else { startedCars = []; return }
        do {
            let r = try await APIService.shared.startedCars(sectionId: sid)
            if selectedSection?.id == sid { serverStartedCars = r.cars ?? [] }
        } catch {}
        publishCars()
    }

    /// Server lists with this phone's not-yet-synced times laid on top.
    /// Offline, the finish marshal can't see new starts, so every car is listed (started first).
    private func publishCars() {
        let sid = selectedSection?.id
        let pending = outbox.filter { $0.sectionId == sid && $0.isWaiting }
        func overlay(_ list: [CarEntry]) -> [CarEntry] {
            list.map { car in car.applying(pending.filter { $0.car == car.carNumber }) }
        }
        allCars = overlay(serverAllCars)
        if !Connectivity.shared.online && !allCars.isEmpty {
            startedCars = allCars.filter { $0.hasStarted } + allCars.filter { !$0.hasStarted }
        } else {
            var started = overlay(serverStartedCars)
            // Cars this phone started that the server list doesn't show yet
            let known = Set(started.map { $0.carNumber })
            started += allCars.filter { $0.hasStarted && !known.contains($0.carNumber) }
            startedCars = started
        }
    }

    // MARK: - Outbox: capture now, send when there is signal

    private func capture(_ kind: PendingTime.Kind, car: String) async {
        guard let section = selectedSection else {
            setResult("Select a section first", isError: true); return
        }
        let item = PendingTime(kind: kind, sectionId: section.id, sectionCode: section.sectionCode,
                               car: car, capturedAt: TimeSync.shared.now())
        updateOutbox { $0 + [item] }
        publishCars()
        let message = await syncNow(first: item.id)
        if outbox.contains(where: { $0.id == item.id && $0.state == .pending }) {
            let t = TimeSync.shared.formatServer(item.capturedAt).dropFirst(11)
            setResult("📴 No signal · #\(car) \(item.kindLabel) \(t) saved on phone, will sync", isError: false)
        } else if let message {
            setResult(message.text, isError: message.isError)
        }
        await loadRecentTimes()
    }

    private func updateOutbox(_ change: ([PendingTime]) -> [PendingTime]) {
        outbox = change(outbox)
        OfflineStore.shared.saveOutbox(outbox)
    }

    private func replace(_ item: PendingTime, with new: PendingTime?) {
        updateOutbox { list in list.compactMap { $0.id == item.id ? new : $0 } }
    }

    /// Marshal removes an entry (e.g. a refused or already-corrected time).
    func discardPending(_ id: String) {
        updateOutbox { $0.filter { $0.id != id } }
        publishCars()
    }

    func retrySync() { Task { _ = await syncNow(force: true) } }

    /// Sends waiting times, oldest first; stops at the first lack of signal. Refused items are
    /// kept and retried on forced rounds (a finish can arrive before the start marshal's
    /// own offline start has synced). Returns the server's message for item `first`.
    @discardableResult
    private func syncNow(force: Bool = false, first: String? = nil) async -> (text: String, isError: Bool)? {
        guard !syncRunning else { return nil }
        let queue = outbox.filter { $0.state == .pending || (force && $0.state == .error) }
            .sorted { $0.capturedAt < $1.capturedAt }
        guard !queue.isEmpty else { return nil }
        syncRunning = true; syncing = true
        defer { syncRunning = false; syncing = false }
        var result: (text: String, isError: Bool)? = nil
        var sent = false
        for item in queue {
            do {
                let msg = try await sendOne(item)
                sent = true
                if item.id == first { result = (msg.0, msg.1) }
            } catch {
                if APIService.isOffline(error) { break }
                var bad = item; bad.state = .error; bad.attempts += 1
                bad.note = error.localizedDescription
                replace(item, with: bad)
                if item.id == first { result = ("❌ \(error.localizedDescription)", true) }
            }
        }
        if sent {
            await loadAllCars()
            await loadStartedCars()
        } else {
            publishCars()
        }
        return result
    }

    private func sendOne(_ item: PendingTime) async throws -> (String, Bool) {
        let delayed = TimeSync.shared.now().timeIntervalSince(item.capturedAt) > 1.5
        let at = TimeSync.shared.formatServer(item.capturedAt)
        let (startResp, ffResp) = try await APIService.shared.recordCaptured(item, delayed: delayed)

        if let r = startResp {
            if r.ok == false || r.error != nil { return refused(item, r.error) }
            if !delayed { TimeSync.shared.learnZone(serverLocal: r.startTime, at: TimeSync.shared.now()) }
            if let serverAt = TimeSync.shared.parseServer(r.startTime),
               abs(serverAt.timeIntervalSince(item.capturedAt)) > 1 {
                // Server stamped the sync moment: put the real start back (to the second).
                let hms = String(TimeSync.shared.formatServer(item.capturedAt, fraction: false).dropFirst(11))
                let fix = try? await APIService.shared.setStartTime(sectionId: item.sectionId, car: item.car, startTime: hms)
                if fix == nil || fix?.ok == false || fix?.error != nil {
                    var c = item; c.state = .check
                    c.note = "Server has start \(r.startTime?.prefix(19).dropFirst(11) ?? "?"), tapped at \(at.dropFirst(11)). Correct it in Admin."
                    replace(item, with: c)
                    return ("⚠️ #\(item.car) start synced, but the time needs checking", true)
                }
            }
            replace(item, with: nil)
            return ("✅ Car #\(item.car) started — \(at.dropFirst(11).prefix(8))", false)
        }

        guard let r = ffResp else { return refused(item, nil) }
        if r.ok == false || r.error != nil { return refused(item, r.error) }
        if item.kind == .finish, delayed {
            // The server may have used the moment it received this instead of the tap.
            let cars = try? await APIService.shared.allCars(sectionId: item.sectionId)
            if let car = cars?.cars?.first(where: { $0.carNumber == item.car }),
               let start = TimeSync.shared.parseServer(car.startTime),
               let serverElapsed = car.elapsedSeconds.flatMap(Double.init) {
                let expected = item.capturedAt.timeIntervalSince(start)
                if abs(serverElapsed - expected) > 1 {
                    var c = item; c.state = .check
                    c.note = String(format: "Server stage time %.2f s, but finish was tapped at %@ (%.2f s). Correct it in Admin.",
                                    serverElapsed, String(at.dropFirst(11)), expected)
                    replace(item, with: c)
                    return ("⚠️ #\(item.car) finish synced, but the time needs checking", true)
                }
            }
        }
        replace(item, with: nil)
        if item.kind == .dnf { return ("🔴 DNF — #\(item.car)", false) }
        if r.isJumpStart == true { return ("⚠️ JUMP START! #\(item.car) — \(r.elapsedFmt ?? "")", true) }
        if let t = r.elapsedFmt { return ("✅ Car #\(item.car) — \(t)", false) }
        return ("✅ Finish recorded — #\(item.car)", false)
    }

    private func refused(_ item: PendingTime, _ error: String?) -> (String, Bool) {
        var bad = item; bad.state = .error; bad.attempts += 1
        bad.note = error ?? "Refused by server"
        replace(item, with: bad)
        return ("❌ #\(item.car): \(bad.note ?? "")", true)
    }

    // MARK: - Start marshal taps START for a car
    func recordActualStart(car: String) async {
        await capture(.start, car: car)
    }

    /// Sets a car's start time ("HH:mm:ss") chosen with the + / − buttons, instead of
    /// tapping START at the moment the car leaves.
    func setStartTime(car: String, time: String) async {
        guard let section = selectedSection else { return }
        isBusy = true
        defer { isBusy = false }
        do {
            let r = try await APIService.shared.setStartTime(sectionId: section.id, car: car, startTime: time)
            if r.ok == false || r.error != nil {
                setResult("❌ \(r.error ?? "Could not set the start time")", isError: true)
                return
            }
            // Tell the crew: their app shows READY, the countdown and GO in the last minute.
            let resp = try? await APIService.shared.sendComm(
                message: "\(section.sectionCode) START TIME \(time) · Car #\(car)",
                target: "specific", targetCar: car, priority: "normal")
            let sent = resp != nil && resp?.ok != false && resp?.error == nil
            setResult("✅ Car #\(car) start time \(time)" + (sent ? " · sent to driver" : ""), isError: false)
            await loadAllCars()
        } catch {
            setResult(error.localizedDescription, isError: true)
        }
    }

    /// Cancels a car's recorded start and gives it a new start time ("HH:mm:ss").
    /// Optionally sends the crew an urgent COM message with the new time.
    func restartCar(_ car: String, newTime: String, reason: String?, notifyDriver: Bool) async {
        guard let section = selectedSection else { return }
        isBusy = true
        defer { isBusy = false }
        do {
            let r = try await APIService.shared.setStartTime(sectionId: section.id, car: car, startTime: newTime)
            if r.ok == false || r.error != nil {
                setResult("❌ \(r.error ?? "Could not set the new start time")", isError: true)
                return
            }
            var msg = "Start cancelled · car #\(car) new start \(newTime)"
            if notifyDriver {
                let why = reason.map { " (\($0))" } ?? ""
                let resp = try? await APIService.shared.sendComm(
                    message: "\(section.sectionCode) start cancelled\(why). Your NEW start time is \(newTime). Car #\(car)",
                    target: "specific", targetCar: car, priority: "urgent")
                let sent = resp != nil && resp?.ok != false && resp?.error == nil
                msg += sent ? " · driver notified" : " · driver NOT notified"
            }
            setResult(msg, isError: false)
            await loadAllCars()
        } catch {
            setResult(error.localizedDescription, isError: true)
        }
    }

    // MARK: - Section starts (cars with admin-entered departure times)
    func loadSectionStarts() async {
        guard let sid = selectedSection?.id else { sectionStarts = []; return }
        do {
            let r = try await APIService.shared.sectionStarts(sectionId: sid)
            sectionStarts = r.starts ?? []
        } catch {}
    }

    // MARK: - Tap-to-finish for a specific car
    func recordFFForCar(_ car: String) async {
        await capture(.finish, car: car)
    }

    func recordDNFForCar(_ car: String) async {
        await capture(.dnf, car: car)
    }

    // MARK: - Alerts
    func pollAlerts() async {
        do {
            let r = try await APIService.shared.alerts(since: lastAlertId)
            let new = (r.alerts ?? []).filter { !$0.isAcknowledged.value }
            for a in new where a.id > lastAlertId { lastAlertId = a.id }
            // Merge new unacked alerts
            let existingIds = Set(activeAlerts.map { $0.id })
            let toAdd = new.filter { !existingIds.contains($0.id) }
            activeAlerts.insert(contentsOf: toAdd, at: 0)
        } catch {}
    }

    func ackAlert(_ alert: AlertItem) async {
        _ = try? await APIService.shared.ackAlert(id: alert.id)
        activeAlerts.removeAll { $0.id == alert.id }
    }

    // MARK: - Section status
    func setStatus(_ status: String, for section: Section) async {
        _ = try? await APIService.shared.setSectionStatus(id: section.id, status: status)
        await loadSections()
        await pollAlerts()
    }

    // MARK: - Polling lifecycle
    func startPolling() {
        pollTask = Task {
            await loadSections()
            await loadRecentTimes()
            await loadAllCars()
            await loadStartedCars()
            var tick = 0
            while !Task.isCancelled {
                tick += 1
                if outbox.contains(where: { $0.isWaiting }) {
                    await syncNow(force: tick % 5 == 0)
                }
                await pollAlerts()
                await loadRecentTimes()
                await loadStartedCars() // keep finish marshal's list fresh
                try? await Task.sleep(nanoseconds: 3_000_000_000)
            }
        }
    }

    func stopPolling() {
        pollTask?.cancel()
        pollTask = nil
        stopTimer()
    }

    // MARK: - Private
    private func setResult(_ msg: String, isError: Bool) {
        resultMessage = msg
        resultIsError = isError
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            if resultMessage == msg { resultMessage = "" }
        }
    }
}
