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

    // MARK: - Record FF
    func recordFF() async {
        let car = carNumber.uppercased().trimmingCharacters(in: .whitespaces)
        guard let sid = selectedSection?.id, !car.isEmpty else {
            setResult("Select section and enter car number", isError: true); return
        }
        stopTimer()
        isBusy = true
        do {
            let r = try await APIService.shared.recordFF(sectionId: sid, car: car)
            if let e = r.error { setResult(e, isError: true) }
            else if r.isJumpStart == true {
                setResult("⚠️ JUMP START! Car #\(car) — \(r.elapsedFmt ?? "")", isError: true)
            } else if let t = r.elapsedFmt {
                setResult("✅ FF Recorded — #\(car) — \(t)", isError: false)
            } else {
                setResult("✅ FF Recorded — #\(car) (no start time)", isError: false)
            }
        } catch {
            setResult(error.localizedDescription, isError: true)
        }
        carNumber = ""; elapsed = 0
        await loadRecentTimes()
        isBusy = false
    }

    func recordDNF() async {
        let car = carNumber.uppercased().trimmingCharacters(in: .whitespaces)
        guard let sid = selectedSection?.id, !car.isEmpty else {
            setResult("Select section and enter car number", isError: true); return
        }
        stopTimer()
        isBusy = true
        do {
            let r = try await APIService.shared.recordFF(sectionId: sid, car: car, isDnf: true)
            if r.ok == true { setResult("🔴 DNF recorded — #\(car)", isError: false) }
        } catch {
            setResult(error.localizedDescription, isError: true)
        }
        carNumber = ""; elapsed = 0
        await loadRecentTimes()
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
            allCars = r.cars ?? []
        } catch {}
    }

    // MARK: - Started cars (finish marshal)
    func loadStartedCars() async {
        guard let sid = selectedSection?.id else { startedCars = []; return }
        do {
            let r = try await APIService.shared.startedCars(sectionId: sid)
            startedCars = r.cars ?? []
        } catch {}
    }

    // MARK: - Start marshal taps START for a car
    func recordActualStart(car: String) async {
        guard let sid = selectedSection?.id else { return }
        isBusy = true
        do {
            let r = try await APIService.shared.recordActualStart(sectionId: sid, car: car)
            if let e = r.error {
                setResult("❌ \(e)", isError: true)
            } else {
                setResult("✅ Car #\(car) started — \(r.startTime?.components(separatedBy: " ").last?.prefix(8) ?? "")", isError: false)
                await loadAllCars()
            }
        } catch {
            setResult(error.localizedDescription, isError: true)
        }
        isBusy = false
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
                    message: "\(section.sectionCode) start cancelled\(why). Your NEW start time is \(newTime).",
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
        guard let sid = selectedSection?.id else { return }
        isBusy = true
        do {
            let r = try await APIService.shared.recordFF(sectionId: sid, car: car)
            if let e = r.error {
                setResult("❌ \(e)", isError: true)
            } else if r.isJumpStart == true {
                setResult("⚠️ JUMP START! #\(car) — \(r.elapsedFmt ?? "")", isError: true)
            } else if let t = r.elapsedFmt {
                setResult("✅ Car #\(car) — \(t)", isError: false)
            } else {
                setResult("✅ Finish recorded — #\(car) (no start time set)", isError: false)
            }
        } catch {
            setResult(error.localizedDescription, isError: true)
        }
        await loadRecentTimes()
        await loadStartedCars()
        isBusy = false
    }

    func recordDNFForCar(_ car: String) async {
        guard let sid = selectedSection?.id else { return }
        isBusy = true
        do {
            let r = try await APIService.shared.recordFF(sectionId: sid, car: car, isDnf: true)
            if r.ok == true { setResult("🔴 DNF — #\(car)", isError: false) }
        } catch {
            setResult(error.localizedDescription, isError: true)
        }
        await loadRecentTimes()
        await loadStartedCars()
        isBusy = false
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
            while !Task.isCancelled {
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
