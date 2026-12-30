import SwiftUI

// MARK: - Root: routes to Start or Finish view based on marshal role
struct TimeEntryView: View {
    @ObservedObject var vm: MarshalViewModel
    let checkpointType: String   // "start", "ff", or anything else → show both

    var body: some View {
        Group {
            if checkpointType == "start" {
                StartMarshalView(vm: vm)
            } else if checkpointType == "ff" {
                FinishMarshalView(vm: vm)
            } else {
                // Admin / unknown — show finish view with manual entry
                FinishMarshalView(vm: vm)
            }
        }
    }
}

// ─────────────────────────────────────────────────────────────
// MARK: - START FOCUS VIEW (full-screen overlay)
// Appears when the marshal taps a car. Shows driver/co-driver
// names large, the live clock front-and-center, and a giant START
// button so the marshal can capture the precise departure instant.
// ─────────────────────────────────────────────────────────────
struct StartFocusView: View {
    let car: CarEntry
    @ObservedObject var vm: MarshalViewModel
    @Binding var isPresented: Bool

    @State private var now: Date = Date()
    @State private var clockTimer: Timer? = nil
    @State private var tapped = false
    @State private var startAt: Date = Date()
    @State private var startAtReady = false

    private static let hms: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "HH:mm:ss"
        return f
    }()
    private var startAtText: String { Self.hms.string(from: startAt) }

    /// Today at the clock time in a server timestamp ("yyyy-MM-dd HH:mm:ss…"), or nil.
    private static func todayAt(_ ts: String?) -> Date? {
        guard let ts = ts, ts.count >= 19 else { return nil }
        let parts = ts.dropFirst(11).prefix(8).split(separator: ":").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return Calendar.current.date(bySettingHour: parts[0], minute: parts[1], second: parts[2], of: Date())
    }

    /// One minute after the latest start time on this stage, or the next free minute.
    private func suggestedStart() -> Date {
        let latest = vm.allCars.filter { $0.carNumber != car.carNumber }.compactMap { Self.todayAt($0.startTime) }.max()
        if let l = latest {
            let minute = Calendar.current.dateInterval(of: .minute, for: l)?.start ?? l
            return minute.addingTimeInterval(60)
        }
        return RestartStartSheet.nextStartMinute()
    }

    private func stepButton(_ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 16, weight: .heavy))
                .foregroundColor(.rhBrand)
                .padding(.horizontal, 12)
                .padding(.vertical, 12)
                .background(Color.white)
                .cornerRadius(12)
        }
        .disabled(tapped)
    }

    private var clockMain: String {
        let c = Calendar.current.dateComponents([.hour, .minute, .second], from: now)
        return String(format: "%02d:%02d:%02d", c.hour ?? 0, c.minute ?? 0, c.second ?? 0)
    }

    private var clockFraction: String {
        let us = Calendar.current.component(.nanosecond, from: now) / 1_000
        return String(format: ".%06d", us)
    }

    var body: some View {
        ZStack {
            LinearGradient(colors: [.rhBrandDark, .rhNight], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()

            VStack(spacing: 0) {

                // ── TOP: back bar ──────────────────────────────
                HStack {
                    Button(action: { isPresented = false }) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Back")
                    Spacer()
                    Text("START LINE")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.white.opacity(0.55))
                        .tracking(3)
                    Spacer()
                    Color.clear.frame(width: 44, height: 44)   // balance the back button
                }
                .padding(.horizontal, 8)
                .padding(.top, 4)

                Spacer(minLength: 0)

                // ── CLOCK: HH:MM:SS fills the width, fraction below ──
                VStack(spacing: 0) {
                    Text("LIVE CLOCK")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.white.opacity(0.55))
                        .tracking(3)
                        .padding(.bottom, 2)

                    Text(clockMain)
                        .font(.system(size: 120, weight: .bold, design: .monospaced))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.2)
                        .padding(.horizontal, 16)

                    Text(clockFraction)
                        .font(.system(size: 34, weight: .bold, design: .monospaced))
                        .foregroundColor(.white.opacity(0.8))
                        .lineLimit(1)
                }
                .padding(.bottom, 28)

                // ── CAR BADGE ─────────────────────────────────
                Text("CAR #\(car.carNumber)")
                    .font(.system(size: 20, weight: .heavy, design: .monospaced))
                    .foregroundColor(.white)
                    .padding(.horizontal, 22).padding(.vertical, 8)
                    .background(Color.rhRed)
                    .cornerRadius(12)

                // ── DRIVER NAME (BIG) ─────────────────────────
                Text(car.driverName ?? "Car \(car.carNumber)")
                    .font(.system(size: 40, weight: .heavy))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.5)
                    .padding(.horizontal, 24)
                    .padding(.top, 16)

                // ── CO-DRIVER ─────────────────────────────────
                if let co = car.coDriverName, !co.isEmpty {
                    HStack(spacing: 8) {
                        Text("CO-DRIVER")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.white.opacity(0.45))
                            .tracking(2)
                        Text(co)
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundColor(.white.opacity(0.85))
                    }
                    .padding(.top, 8)
                }

                // ── CAR CLASS ─────────────────────────────────
                if let cls = car.carClass, !cls.isEmpty {
                    Text(cls)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white.opacity(0.8))
                        .padding(.horizontal, 12).padding(.vertical, 4)
                        .overlay(Capsule().stroke(Color.white.opacity(0.3)))
                        .padding(.top, 10)
                }

                Spacer(minLength: 28)

                // ── START TIME: set with + / − (no need to tap at the instant) ──
                VStack(spacing: 8) {
                    Text("START TIME")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.white.opacity(0.55))
                        .tracking(3)
                    HStack(spacing: 10) {
                        stepButton("−1 min") { startAt = startAt.addingTimeInterval(-60) }
                        Text(startAtText)
                            .font(.system(size: 36, weight: .heavy, design: .monospaced))
                            .foregroundColor(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                            .frame(maxWidth: .infinity)
                        stepButton("+1 min") { startAt = startAt.addingTimeInterval(60) }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 14)

                Button(action: {
                    guard !tapped else { return }
                    tapped = true
                    let time = startAtText
                    Task {
                        await vm.setStartTime(car: car.carNumber, time: time)
                        await MainActor.run { isPresented = false }
                    }
                }) {
                    HStack(spacing: 12) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 30, weight: .bold))
                        Text("SET \(startAtText)")
                            .font(.system(size: 32, weight: .heavy, design: .monospaced))
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 22)
                    .background(tapped ? Color.rhGreen.opacity(0.5) : Color.rhGreen)
                    .foregroundColor(.white)
                    .cornerRadius(22)
                    .shadow(color: Color.black.opacity(0.35), radius: 16, y: 6)
                }
                .disabled(vm.isBusy || tapped)
                .padding(.horizontal, 24)

                // Still possible: record the exact instant the car leaves.
                Button(action: {
                    guard !tapped else { return }
                    tapped = true
                    Task {
                        await vm.recordActualStart(car: car.carNumber)
                        await MainActor.run { isPresented = false }
                    }
                }) {
                    Label("Start now (tap as the car leaves)", systemImage: "play.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white.opacity(0.75))
                        .padding(.vertical, 10)
                }
                .disabled(vm.isBusy || tapped)
                .padding(.top, 6)

                Spacer(minLength: 24)
            }
        }
        .onAppear {
            if !startAtReady { startAt = suggestedStart(); startAtReady = true }
            clockTimer = Timer.scheduledTimer(withTimeInterval: 0.01, repeats: true) { _ in
                now = Date()
            }
        }
        .onDisappear {
            clockTimer?.invalidate()
            clockTimer = nil
        }
    }
}

// ─────────────────────────────────────────────────────────────
// MARK: - START MARSHAL VIEW
// Shows all registered cars. Marshal taps a car to open the
// full-screen start capture.
// ─────────────────────────────────────────────────────────────
struct StartMarshalView: View {
    @ObservedObject var vm: MarshalViewModel
    @State private var pollTimer: Timer? = nil
    @State private var secondsToRefresh: Int = 15
    @State private var focusCar: CarEntry? = nil
    @State private var alreadyStarted: CarEntry? = nil

    private var startedCount: Int { vm.allCars.filter { $0.hasStarted }.count }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {

                ClockPanel(vm: vm) {
                    if !vm.allCars.isEmpty {
                        VStack(alignment: .trailing, spacing: 0) {
                            Text("\(startedCount) / \(vm.allCars.count)")
                                .font(.system(size: 22, weight: .heavy))
                                .foregroundColor(.white)
                            Text("STARTED")
                                .font(.system(size: 11, weight: .bold))
                                .tracking(1.2)
                                .foregroundColor(.white.opacity(0.65))
                        }
                    }
                }

                // Result banner
                if !vm.resultMessage.isEmpty {
                    ResultBanner(message: vm.resultMessage, isError: vm.resultIsError)
                }

                // Car grid
                if vm.selectedSection == nil {
                    EmptyStateView(icon: "flag.fill", title: "No section selected",
                                   message: "Choose a section above to see the start list.")
                        .rhCard()
                } else {
                    startCarGrid
                }

                // Recent times
                RecentTimesCard(vm: vm)
            }
            .padding(14)
        }
        .background(Color.rhBG.ignoresSafeArea())
        .fullScreenCover(item: $focusCar) { car in
            StartFocusView(car: car, vm: vm, isPresented: Binding(
                get: { focusCar != nil },
                set: { if !$0 { focusCar = nil } }
            ))
        }
        .sheet(item: $alreadyStarted) { car in
            RestartStartSheet(car: car) { time, reason, notify in
                Task { await vm.restartCar(car.carNumber, newTime: time, reason: reason, notifyDriver: notify) }
            }
        }
        .onAppear { startStartPolling() }
        .onDisappear { stopStartPolling() }
        .onChange(of: vm.selectedSection?.id) { _ in
            Task {
                await vm.loadAllCars()
                await vm.loadRecentTimes()
            }
            resetStartCountdown()
        }
    }

    // MARK: - Auto-poll (Start)
    private func startStartPolling() {
        stopStartPolling()
        secondsToRefresh = 15
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
            secondsToRefresh -= 1
            if secondsToRefresh <= 0 {
                Task {
                    await vm.loadAllCars()
                    await vm.loadRecentTimes()
                }
                secondsToRefresh = 15
            }
        }
    }
    private func stopStartPolling() { pollTimer?.invalidate(); pollTimer = nil }
    private func resetStartCountdown() { secondsToRefresh = 15 }

    // MARK: Car grid for start marshal
    @ViewBuilder
    private var startCarGrid: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionLabel(text: "Tap a car to start · tap a started car to cancel")
                Text("↻ \(secondsToRefresh)s")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundColor(.rhFG3)
                RefreshButton { Task { await vm.loadAllCars() }; resetStartCountdown() }
            }

            if vm.allCars.isEmpty {
                EmptyStateView(icon: "car.2.fill", title: "No cars loaded",
                               message: "No registered cars found. Add drivers in the admin panel.")
                    .rhCard()
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 10)], spacing: 10) {
                    ForEach(vm.allCars) { car in
                        StartCarTile(car: car)
                            .onTapGesture {
                                if car.hasStarted { alreadyStarted = car } else { focusCar = car }
                            }
                    }
                }
            }
        }
    }
}

/// Square grid tile for one car on the start list.
struct StartCarTile: View {
    let car: CarEntry

    private var lastName: String {
        (car.driverName ?? "").split(separator: " ").last.map(String.init) ?? ""
    }

    var body: some View {
        VStack(spacing: 2) {
            Text(car.carNumber)
                .font(.system(size: 26, weight: .heavy))
                .foregroundColor(car.hasStarted ? .rhGreen : .rhFG)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(lastName)
                .font(.system(size: 11))
                .foregroundColor(.rhFG2)
                .lineLimit(1)
            if car.hasStarted {
                HStack(spacing: 2) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 9, weight: .bold))
                    Text(car.startTimeShort)
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                }
                .foregroundColor(.rhGreen)
                .padding(.top, 2)
            } else {
                Text("READY")
                    .font(.system(size: 10, weight: .heavy))
                    .tracking(1)
                    .foregroundColor(.rhBrand)
                    .padding(.top, 2)
            }
        }
        .padding(6)
        .frame(maxWidth: .infinity)
        .aspectRatio(1, contentMode: .fit)
        .background(car.hasStarted ? Color.rhGreenLight : Color.rhSurface)
        .cornerRadius(14)
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(car.hasStarted ? Color.rhGreen.opacity(0.35) : Color.rhBorder, lineWidth: 1)
        )
        .contentShape(Rectangle())
    }
}

// ─────────────────────────────────────────────────────────────
// MARK: - FINISH MARSHAL VIEW
// Shows cars that have been started. Marshal taps FINISH
// when the car crosses the flying finish line.
// Elapsed time = server finish timestamp − server start timestamp
// ─────────────────────────────────────────────────────────────
struct FinishMarshalView: View {
    @ObservedObject var vm: MarshalViewModel
    var marshalName: String = ""
    @State private var pollTimer: Timer? = nil
    @State private var secondsToRefresh: Int = 10
    @State private var showFinished = true
    /// Car this marshal just finished — offered for printing once the server confirms it.
    @State private var justFinished: String? = nil
    @State private var confirmDNF: CarEntry? = nil
    @State private var confirmManualDNF = false

    // Split startedCars into in-transit and finished
    private var inTransitCars: [CarEntry] { vm.startedCars.filter { !$0.hasFinished } }
    private var finishedCars:  [CarEntry] { vm.startedCars.filter {  $0.hasFinished } }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {

                ClockPanel(vm: vm) {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 12, weight: .bold))
                        Text("\(secondsToRefresh)s")
                            .font(.system(size: 13, weight: .bold, design: .monospaced))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.16))
                    .clipShape(Capsule())
                }

                HStack(spacing: 10) {
                    StatTile(label: "In transit", value: "\(inTransitCars.count)", color: .rhGreen)
                    StatTile(label: "Finished", value: "\(finishedCars.count)", color: .rhBrand)
                }

                // Result banner
                if !vm.resultMessage.isEmpty {
                    ResultBanner(message: vm.resultMessage, isError: vm.resultIsError)
                }

                if vm.selectedSection != nil {
                    if let car = finishedCars.first(where: { $0.carNumber == justFinished }) {
                        readyToPrintCard(car)
                    }
                    inTransitSection
                    if !finishedCars.isEmpty { finishedSection }
                }

                // Manual entry fallback
                manualEntryCard

                // Recent times
                RecentTimesCard(vm: vm)
            }
            .padding(14)
        }
        .background(Color.rhBG.ignoresSafeArea())
        .onAppear { startPolling() }
        .onDisappear { stopPolling() }
        .onChange(of: vm.selectedSection?.id) { _ in
            Task {
                await vm.loadStartedCars()
                await vm.loadRecentTimes()
            }
            resetCountdown()
        }
        .confirmationDialog(
            "Mark car #\(confirmDNF?.carNumber ?? "") as DNF?",
            isPresented: Binding(get: { confirmDNF != nil }, set: { if !$0 { confirmDNF = nil } }),
            titleVisibility: .visible
        ) {
            Button("Confirm DNF", role: .destructive) {
                if let car = confirmDNF {
                    Task { await vm.recordDNFForCar(car.carNumber) }
                    resetCountdown()
                }
                confirmDNF = nil
            }
            Button("Cancel", role: .cancel) { confirmDNF = nil }
        } message: {
            Text("This records the car as Did Not Finish for this stage.")
        }
        .confirmationDialog(
            "Mark car #\(vm.carNumber) as DNF?",
            isPresented: $confirmManualDNF,
            titleVisibility: .visible
        ) {
            Button("Confirm DNF", role: .destructive) { Task { await vm.recordDNF() } }
            Button("Cancel", role: .cancel) { }
        }
    }

    // MARK: - Auto-poll
    private func startPolling() {
        stopPolling()
        secondsToRefresh = 10
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
            secondsToRefresh -= 1
            if secondsToRefresh <= 0 {
                Task {
                    await vm.loadStartedCars()
                    await vm.loadRecentTimes()
                }
                secondsToRefresh = 10
            }
        }
    }
    private func stopPolling() { pollTimer?.invalidate(); pollTimer = nil }
    private func resetCountdown() { secondsToRefresh = 10 }

    // MARK: - IN TRANSIT
    @ViewBuilder
    private var inTransitSection: some View {
        VStack(spacing: 10) {
            HStack {
                SectionLabel(text: "In transit — \(inTransitCars.count) on stage", color: .rhGreen)
                RefreshButton {
                    Task { await vm.loadStartedCars() }
                    resetCountdown()
                }
            }

            if inTransitCars.isEmpty {
                EmptyStateView(
                    icon: "checkmark.circle.fill",
                    title: vm.startedCars.isEmpty ? "No cars on stage yet" : "All cars finished",
                    message: vm.startedCars.isEmpty ? "Cars appear here as soon as the start marshal releases them."
                                                    : "Every started car has a finish time or DNF."
                )
                .rhCard()
            } else {
                ForEach(inTransitCars) { car in
                    InTransitCard(
                        car: car,
                        busy: vm.isBusy,
                        onFinish: {
                            Task { await vm.recordFFForCar(car.carNumber) }
                            justFinished = car.carNumber
                            resetCountdown()
                        },
                        onDNF: { confirmDNF = car }
                    )
                }
            }
        }
    }

    // MARK: - FINISHED (collapsible)
    @ViewBuilder
    private var finishedSection: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "checkmark.circle.fill").foregroundColor(.rhBrand)
                Text("Finished · \(finishedCars.count) car\(finishedCars.count == 1 ? "" : "s")")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.rhFG)
                Spacer()
                Button(action: printAll) {
                    Label("Print all", systemImage: "printer.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.rhBrand)
                }
                .buttonStyle(.borderless)
                Image(systemName: showFinished ? "chevron.up" : "chevron.down")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.rhFG2)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Color.rhSurface)
            .cornerRadius(14)
            .contentShape(Rectangle())
            .onTapGesture {
                withAnimation(.easeInOut(duration: 0.2)) { showFinished.toggle() }
            }

            if showFinished {
                ForEach(finishedCars) { car in finishedRow(car) }
            }
        }
    }

    @ViewBuilder
    private func finishedRow(_ car: CarEntry) -> some View {
        HStack(spacing: 10) {
            Text("#\(car.carNumber)")
                .font(.system(size: 15, weight: .heavy))
                .foregroundColor(.rhBrand)
                .frame(width: 52, alignment: .leading)
            Text(car.driverName ?? "Car \(car.carNumber)")
                .font(.system(size: 14))
                .foregroundColor(.rhFG)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            if car.isDnf?.value == true {
                StatusPill(text: "DNF", color: .rhRed, background: .rhRedLight)
            } else {
                Text(formatElapsed(Double(car.elapsedSeconds ?? "")))
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundColor(.rhFG)
            }
            Button { printCar(car) } label: {
                Image(systemName: "printer.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.rhBrand)
                    .frame(width: 36, height: 36)
                    .background(Color.rhBrandLight)
                    .clipShape(Circle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Print time card for car \(car.carNumber)")
        }
        .padding(.leading, 16)
        .padding(.trailing, 8)
        .padding(.vertical, 8)
        .background(Color.rhSurface)
        .cornerRadius(10)
    }

    // MARK: - Printing
    private func printCar(_ car: CarEntry) {
        Task { @MainActor in
            await vm.loadRecentTimes()
            let slip = ResultPrinter.slip(for: car, section: vm.selectedSection,
                                          results: vm.recentTimes, marshalName: marshalName)
            ResultPrinter.printSlip(slip)
        }
    }

    private func printAll() {
        Task { @MainActor in
            await vm.loadRecentTimes()
            let slips = finishedCars.map {
                ResultPrinter.slip(for: $0, section: vm.selectedSection,
                                   results: vm.recentTimes, marshalName: marshalName)
            }
            ResultPrinter.printSheet(section: vm.selectedSection, slips: slips, marshalName: marshalName)
        }
    }

    @ViewBuilder
    private func readyToPrintCard(_ car: CarEntry) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Car #\(car.carNumber) finished")
                    .font(.system(size: 16, weight: .heavy))
                    .foregroundColor(.rhFG)
                Text(car.isDnf?.value == true ? "DNF · time card ready to print"
                     : "\(formatElapsed(Double(car.elapsedSeconds ?? ""))) · time card ready")
                    .font(.system(size: 13, design: .monospaced))
                    .foregroundColor(.rhFG2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                printCar(car)
                justFinished = nil
            } label: {
                Label("PRINT", systemImage: "printer.fill")
                    .font(.system(size: 15, weight: .heavy))
                    .foregroundColor(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color.rhBrand)
                    .cornerRadius(10)
            }
            Button { justFinished = nil } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.rhFG2)
                    .frame(width: 32, height: 32)
            }
            .accessibilityLabel("Dismiss")
        }
        .padding(.leading, 14)
        .padding(.trailing, 6)
        .padding(.vertical, 12)
        .background(Color.rhBrandLight)
        .cornerRadius(14)
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.rhBrand.opacity(0.4), lineWidth: 1))
    }

    // MARK: - Manual entry
    @ViewBuilder
    private var manualEntryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(text: "Manual entry")
            Text("Use only if a car is not listed above.")
                .font(.system(size: 12)).foregroundColor(.rhFG2)
            HStack(spacing: 10) {
                TextField("CAR #", text: $vm.carNumber)
                    .keyboardType(.numberPad)
                    .font(.system(size: 22, weight: .bold, design: .monospaced))
                    .multilineTextAlignment(.center)
                    .foregroundColor(.rhFG)
                    .textInputAutocapitalization(.characters)
                    .rhField()
                    .frame(maxWidth: 110)

                Button(action: { Task { await vm.recordFF() }; resetCountdown() }) {
                    Text("FINISH")
                }
                .buttonStyle(GreenButton())
                .disabled(vm.isBusy || vm.carNumber.trimmingCharacters(in: .whitespaces).isEmpty)

                Button("DNF") { confirmManualDNF = true }
                    .buttonStyle(RedButton())
                    .frame(maxWidth: 80)
                    .disabled(vm.isBusy || vm.carNumber.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .rhCard()
    }
}

/// White card for a car that is on stage, with a green accent stripe and FINISH / DNF buttons.
struct InTransitCard: View {
    let car: CarEntry
    let busy: Bool
    let onFinish: () -> Void
    let onDNF: () -> Void

    @State private var pulse = false

    var body: some View {
        HStack(spacing: 0) {
            Rectangle().fill(Color.rhGreen).frame(width: 5)

            HStack(spacing: 12) {
                Circle()
                    .fill(Color.rhGreen)
                    .frame(width: 10, height: 10)
                    .scaleEffect(pulse ? 1.25 : 0.8)
                    .animation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true), value: pulse)
                    .onAppear { pulse = true }

                VStack(alignment: .leading, spacing: 2) {
                    Text("#\(car.carNumber)")
                        .font(.system(size: 20, weight: .heavy))
                        .foregroundColor(.rhFG)
                    Text(car.driverName ?? "Car \(car.carNumber)")
                        .font(.system(size: 13))
                        .foregroundColor(.rhFG2)
                        .lineLimit(1)
                    Text("Started \(car.startTimeShort)")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundColor(.rhGreen)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(spacing: 6) {
                    Button(action: onFinish) {
                        Text("FINISH")
                            .font(.system(size: 15, weight: .heavy))
                            .foregroundColor(.white)
                            .frame(width: 104, height: 42)
                            .background(Color.rhGreen)
                            .cornerRadius(10)
                    }
                    .disabled(busy)

                    Button(action: onDNF) {
                        Text("DNF")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.rhRed)
                            .frame(width: 104, height: 32)
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.rhRed.opacity(0.6), lineWidth: 1))
                    }
                    .disabled(busy)
                }
            }
            .padding(12)
        }
        .background(Color.rhSurface)
        .cornerRadius(14)
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.rhBorder, lineWidth: 1))
    }
}

// ─────────────────────────────────────────────────────────────
// MARK: - Shared sub-views
// ─────────────────────────────────────────────────────────────

/// Section selector inside a card (kept for screens without a clock panel).
struct SectionPickerCard: View {
    @ObservedObject var vm: MarshalViewModel
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(text: "Section / stage")
            SectionMenu(vm: vm)
        }
    }
}

struct ResultBanner: View {
    let message: String
    let isError: Bool
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
            Text(message)
                .font(.system(size: 14, weight: .semibold))
                .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .foregroundColor(.white)
        .padding(14)
        .frame(maxWidth: .infinity)
        .background(isError ? Color.rhRed : Color.rhGreen)
        .cornerRadius(14)
        .transition(.move(edge: .top).combined(with: .opacity))
    }
}

struct RecentTimesCard: View {
    @ObservedObject var vm: MarshalViewModel
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(text: "Recent times")
            if vm.recentTimes.isEmpty {
                EmptyStateView(icon: "stopwatch", title: "No times recorded yet",
                               message: "Stage times appear here as cars finish.")
            } else {
                VStack(spacing: 0) {
                    HStack {
                        Text("CAR").frame(width: 50, alignment: .leading)
                        Text("SS").frame(width: 40, alignment: .leading)
                        Text("TIME").frame(maxWidth: .infinity, alignment: .leading)
                        Text("STATUS").frame(width: 70, alignment: .trailing)
                    }
                    .font(.system(size: 11, weight: .bold)).tracking(1).foregroundColor(.rhFG2)
                    .padding(.vertical, 8).padding(.horizontal, 12)
                    .background(Color.rhBG)

                    ForEach(vm.recentTimes) { t in
                        HStack {
                            Text("#\(t.carNumber)")
                                .font(.system(size: 14, weight: .heavy))
                                .foregroundColor(.rhBrand)
                                .frame(width: 50, alignment: .leading)
                            Text(t.sectionCode ?? "—")
                                .font(.system(size: 13))
                                .foregroundColor(.rhFG2)
                                .frame(width: 40, alignment: .leading)
                            Text(formatElapsed(Double(t.elapsedSeconds ?? "")))
                                .font(.system(size: 14, weight: .bold, design: .monospaced))
                                .foregroundColor(.rhFG)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            timeStatusPill(t).frame(width: 70, alignment: .trailing)
                        }
                        .padding(.vertical, 10).padding(.horizontal, 12)
                        .background(t.isJumpStart.value ? Color.rhRedLight :
                                    t.isDnf.value ? Color.rhAmberLight : Color.clear)
                        if t.id != vm.recentTimes.last?.id {
                            Divider().overlay(Color.rhBorder)
                        }
                    }
                }
                .background(Color.rhSurface)
                .cornerRadius(10)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.rhBorder))
            }
        }
        .rhCard()
    }
}

/// OK / DNF / JUMP pill for a recorded time.
@ViewBuilder
func timeStatusPill(_ t: FFTime) -> some View {
    if t.isJumpStart.value {
        StatusPill(text: "JUMP", color: .white, background: .rhRed)
    } else if t.isDnf.value {
        StatusPill(text: "DNF", color: .rhAmber, background: .rhAmberLight)
    } else {
        StatusPill(text: "OK", color: .rhGreen, background: .rhGreenLight)
    }
}
