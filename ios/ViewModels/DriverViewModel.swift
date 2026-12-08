import Foundation
import SwiftUI

@MainActor
final class DriverViewModel: ObservableObject {

    @Published var sections: [Section]       = []
    @Published var results:  [FFTime]        = []
    @Published var comms:    [Comm]          = []

    // Flash overlay
    @Published var flashResult: FFTime?      = nil
    @Published var showFlash   = false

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
            for c in new where c.id > lastCommId { lastCommId = c.id }
            if !new.isEmpty { comms = new }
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
}
