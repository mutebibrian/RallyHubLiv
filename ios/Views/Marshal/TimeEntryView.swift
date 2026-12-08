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
// MARK: - START MARSHAL VIEW
// Shows all registered cars. Marshal taps ▶ START when the
// car's front wheel crosses the start ramp line.
// ─────────────────────────────────────────────────────────────
// ─────────────────────────────────────────────────────────────
// MARK: - START FOCUS VIEW (full-screen overlay)
// Appears when the marshal taps a car row. Shows driver/co-driver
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

    private var liveClock: String {
        let cal = Calendar.current
        let h  = cal.component(.hour,       from: now)
        let m  = cal.component(.minute,     from: now)
        let s  = cal.component(.second,     from: now)
        let ns = cal.component(.nanosecond, from: now)
        let us = ns / 1_000
        return String(format: "%02d:%02d:%02d.%06d", h, m, s, us)
    }

    var body: some View {
        ZStack {
            // Dark full-screen backdrop
            Color.black.ignoresSafeArea()

            VStack(spacing: 0) {

                // ── TOP: cancel bar ────────────────────────────
                HStack {
                    Button(action: { isPresented = false }) {
                        HStack(spacing: 6) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 15, weight: .semibold))
                            Text("Back")
                                .font(.system(size: 15, weight: .semibold))
                        }
                        .foregroundColor(.rhGold)
                    }
                    Spacer()
                    Text("START LINE")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.white.opacity(0.4))
                        .tracking(2)
                    Spacer()
                    // balance the Back button width
                    Color.clear.frame(width: 60)
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 12)

                Divider().overlay(Color.white.opacity(0.1))

                Spacer(minLength: 0)

                // ── CLOCK ─────────────────────────────────────
                VStack(spacing: 4) {
                    Text("LIVE CLOCK")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.rhAmber.opacity(0.7))
                        .tracking(3)

                    Text(liveClock)
                        .font(.system(size: 42, weight: .bold, design: .monospaced))
                        .foregroundColor(.rhAmber)
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                        .padding(.horizontal, 20)
                }
                .padding(.bottom, 32)

                // ── CAR BADGE ─────────────────────────────────
                Text("CAR #\(car.carNumber)")
                    .font(.system(size: 20, weight: .heavy, design: .monospaced))
                    .foregroundColor(.rhGold)
                    .padding(.horizontal, 20).padding(.vertical, 7)
                    .background(Color.rhGold.opacity(0.12))
                    .cornerRadius(8)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.rhGold.opacity(0.4)))

                // ── DRIVER NAME (BIG) ─────────────────────────
                Text(car.driverName ?? "Car \(car.carNumber)")
                    .font(.system(size: 46, weight: .heavy))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.5)
                    .padding(.horizontal, 24)
                    .padding(.top, 14)

                // ── CO-DRIVER ─────────────────────────────────
                if let co = car.coDriverName, !co.isEmpty {
                    HStack(spacing: 6) {
                        Text("CO-DRIVER")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.white.opacity(0.35))
                            .tracking(2)
                        Text(co)
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundColor(.white.opacity(0.75))
                    }
                    .padding(.top, 8)
                }

                // ── CAR CLASS ─────────────────────────────────
                if let cls = car.carClass, !cls.isEmpty {
                    Text(cls)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.rhFG2)
                        .padding(.top, 6)
                }

                Spacer(minLength: 32)

                // ── START BUTTON ──────────────────────────────
                Button(action: {
                    guard !tapped else { return }
                    tapped = true
                    Task {
                        await vm.recordActualStart(car: car.carNumber)
                        await MainActor.run { isPresented = false }
                    }
                }) {
                    HStack(spacing: 14) {
                        Image(systemName: "flag.checkered")
                            .font(.system(size: 32, weight: .bold))
                        Text("START")
                            .font(.system(size: 38, weight: .heavy))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 26)
                    .background(tapped ? Color.rhGreen.opacity(0.5) : Color.rhGreen)
                    .foregroundColor(.white)
                    .cornerRadius(18)
                    .shadow(color: Color.rhGreen.opacity(0.5), radius: 20, y: 6)
                }
                .disabled(vm.isBusy || tapped)
                .padding(.horizontal, 28)

                // ── INSTRUCTION HINT ──────────────────────────
                Text("Tap START the instant the car's front wheel crosses the ramp line")
                    .font(.system(size: 12))
                    .foregroundColor(.white.opacity(0.35))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
                    .padding(.top, 14)

                Spacer(minLength: 32)
            }
        }
        .onAppear {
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

struct StartMarshalView: View {
    @ObservedObject var vm: MarshalViewModel
    @State private var pollTimer: Timer? = nil
    @State private var secondsToRefresh: Int = 15
    @State private var now: Date = Date()
    @State private var clockTimer: Timer? = nil
    @State private var focusCar: CarEntry? = nil

    private var liveClock: String {
        let cal = Calendar.current
        let h  = cal.component(.hour,        from: now)
        let m  = cal.component(.minute,      from: now)
        let s  = cal.component(.second,      from: now)
        let ns = cal.component(.nanosecond,  from: now)
        let ms = ns / 1_000  // microseconds
        return String(format: "%02d:%02d:%02d.%06d", h, m, s, ms)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {

                // Live clock
                Text(liveClock)
                    .font(.system(size: 28, weight: .bold, design: .monospaced))
                    .foregroundColor(.rhAmber)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity)
                    .background(Color.rhAmber.opacity(0.08))
                    .cornerRadius(8)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.rhAmber.opacity(0.25)))

                // Role banner
                HStack(spacing: 8) {
                    Image(systemName: "flag.fill")
                        .foregroundColor(.rhGreen)
                    Text("START MARSHAL")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.rhGreen)
                        .tracking(1)
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("Tap a car to open the full-screen start capture")
                            .font(.system(size: 11))
                            .foregroundColor(.rhFG2)
                        Text("Auto-refresh in \(secondsToRefresh)s")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundColor(.rhFG2.opacity(0.6))
                    }
                    .multilineTextAlignment(.trailing)
                }
                .padding(12)
                .background(Color.rhGreen.opacity(0.1))
                .cornerRadius(8)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.rhGreen.opacity(0.3)))

                // Section picker
                sectionPicker

                // Result banner
                if !vm.resultMessage.isEmpty {
                    resultBanner
                }

                // Car list
                if vm.selectedSection != nil {
                    startCarListCard
                }

                // Recent times
                recentTimesCard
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
        .onAppear {
            startStartPolling()
            clockTimer = Timer.scheduledTimer(withTimeInterval: 0.01, repeats: true) { _ in
                now = Date()
            }
        }
        .onDisappear {
            stopStartPolling()
            clockTimer?.invalidate()
            clockTimer = nil
        }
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

    // MARK: Car list for start marshal
    @ViewBuilder
    private var startCarListCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("ALL CARS — TAP TO OPEN START SCREEN").font(.caption2).foregroundColor(.rhFG2).tracking(1)
                Spacer()
                refreshButton { Task { await vm.loadAllCars() } }
            }

            if vm.allCars.isEmpty {
                emptyState(icon: "car.2.fill", text: "No registered cars found.\nAdd drivers in the admin panel.")
            } else {
                VStack(spacing: 6) {
                    ForEach(vm.allCars) { car in
                        startCarRow(car)
                    }
                }
            }
        }
        .rhCard()
    }

    @ViewBuilder
    private func startCarRow(_ car: CarEntry) -> some View {
        HStack(spacing: 10) {
            // Car badge
            Text("#\(car.carNumber)")
                .font(.system(size: 17, weight: .heavy, design: .monospaced))
                .foregroundColor(car.hasStarted ? .rhFG2 : .rhGold)
                .frame(width: 54, alignment: .leading)

            // Driver info
            VStack(alignment: .leading, spacing: 2) {
                Text(car.driverName ?? "Car \(car.carNumber)")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(car.hasStarted ? .rhFG2 : .rhFG)
                    .lineLimit(1)
                if let co = car.coDriverName, !co.isEmpty {
                    Text(co)
                        .font(.system(size: 11))
                        .foregroundColor(.rhFG2)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Status / action
            if car.hasStarted {
                VStack(alignment: .trailing, spacing: 2) {
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundColor(.rhGreen)
                        Text("STARTED")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.rhGreen)
                    }
                    Text(car.startTimeShort)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(.rhFG2)
                }
            } else {
                // Chevron hint — tapping the row opens the focus screen
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.rhGreen)
                    .padding(.trailing, 4)
            }
        }
        .padding(10)
        .background(car.hasStarted ? Color.rhSurface2.opacity(0.5) : Color.rhSurface2)
        .cornerRadius(8)
        .overlay(RoundedRectangle(cornerRadius: 8)
            .stroke(car.hasStarted ? Color.rhGreen.opacity(0.3) : Color.rhBorder, lineWidth: 1))
        // Tap → open focus screen (only for cars not yet started)
        .contentShape(Rectangle())
        .onTapGesture {
            guard !car.hasStarted else { return }
            focusCar = car
        }
    }

    // shared subviews
    @ViewBuilder private var sectionPicker: some View {
        SectionPickerCard(vm: vm)
    }
    @ViewBuilder private var resultBanner: some View {
        ResultBanner(message: vm.resultMessage, isError: vm.resultIsError)
    }
    @ViewBuilder private var recentTimesCard: some View {
        RecentTimesCard(vm: vm)
    }
}

// ─────────────────────────────────────────────────────────────
// MARK: - FINISH MARSHAL VIEW
// Shows cars that have been started. Marshal taps 🏁 FINISH
// when the car crosses the flying finish line.
// Elapsed time = server finish timestamp − server start timestamp
// ─────────────────────────────────────────────────────────────
struct FinishMarshalView: View {
    @ObservedObject var vm: MarshalViewModel
    @State private var pollTimer: Timer? = nil
    @State private var secondsToRefresh: Int = 10

    // Split startedCars into in-transit and finished
    private var inTransitCars: [CarEntry] { vm.startedCars.filter { !$0.hasFinished } }
    private var finishedCars:  [CarEntry] { vm.startedCars.filter {  $0.hasFinished } }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {

                // Role banner
                HStack(spacing: 8) {
                    Image(systemName: "flag.checkered.2.crossed")
                        .foregroundColor(.rhGold)
                    Text("FINISH MARSHAL")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.rhGold)
                        .tracking(1)
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("Tap FINISH when car crosses the flying finish")
                            .font(.system(size: 11))
                            .foregroundColor(.rhFG2)
                        Text("Auto-refresh in \(secondsToRefresh)s")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundColor(.rhFG2.opacity(0.6))
                    }
                    .multilineTextAlignment(.trailing)
                }
                .padding(12)
                .background(Color.rhGold.opacity(0.1))
                .cornerRadius(8)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.rhGold.opacity(0.3)))

                // Section picker
                SectionPickerCard(vm: vm)

                // Result banner
                if !vm.resultMessage.isEmpty {
                    ResultBanner(message: vm.resultMessage, isError: vm.resultIsError)
                }

                if vm.selectedSection != nil {
                    // IN TRANSIT — cars started, not yet finished (highlighted)
                    inTransitCard

                    // FINISHED — cars that have been timed
                    if !finishedCars.isEmpty {
                        finishedCarsCard
                    }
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

    // MARK: - IN TRANSIT card
    @ViewBuilder
    private var inTransitCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                HStack(spacing: 6) {
                    Circle()
                        .fill(Color.rhGreen)
                        .frame(width: 8, height: 8)
                    Text("IN TRANSIT — \(inTransitCars.count) CAR\(inTransitCars.count == 1 ? "" : "S") ON STAGE")
                        .font(.caption2).foregroundColor(.rhGreen).tracking(1)
                }
                Spacer()
                refreshButton {
                    Task { await vm.loadStartedCars() }
                    resetCountdown()
                }
            }

            if inTransitCars.isEmpty {
                emptyState(icon: "car.fill",
                           text: "No cars currently on stage.\nWaiting for start marshal.")
            } else {
                VStack(spacing: 6) {
                    ForEach(inTransitCars) { car in
                        inTransitRow(car)
                    }
                }
            }
        }
        .padding(12)
        .background(Color.rhGreen.opacity(0.06))
        .cornerRadius(10)
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.rhGreen.opacity(0.4), lineWidth: 1.5))
    }

    @ViewBuilder
    private func inTransitRow(_ car: CarEntry) -> some View {
        HStack(spacing: 10) {
            // Pulsing indicator
            Circle()
                .fill(Color.rhGreen)
                .frame(width: 8, height: 8)

            // Car badge
            Text("#\(car.carNumber)")
                .font(.system(size: 17, weight: .heavy, design: .monospaced))
                .foregroundColor(.rhGold)
                .frame(width: 54, alignment: .leading)

            // Driver + start time
            VStack(alignment: .leading, spacing: 2) {
                Text(car.driverName ?? "Car \(car.carNumber)")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.rhFG)
                    .lineLimit(1)
                HStack(spacing: 4) {
                    Image(systemName: "play.circle.fill")
                        .font(.system(size: 10))
                        .foregroundColor(.rhGreen)
                    Text("Started \(car.startTimeShort)")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(.rhFG2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // FINISH / DNF buttons
            HStack(spacing: 6) {
                Button(action: {
                    Task { await vm.recordFFForCar(car.carNumber) }
                    resetCountdown()
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "flag.checkered.2.crossed")
                            .font(.system(size: 11, weight: .bold))
                        Text("FINISH")
                            .font(.system(size: 12, weight: .bold))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 9)
                    .background(Color.rhGreen)
                    .foregroundColor(.white)
                    .cornerRadius(8)
                }
                .disabled(vm.isBusy)

                Button(action: {
                    Task { await vm.recordDNFForCar(car.carNumber) }
                    resetCountdown()
                }) {
                    Text("DNF")
                        .font(.system(size: 11, weight: .bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 9)
                        .background(Color.rhAmber)
                        .foregroundColor(.black)
                        .cornerRadius(8)
                }
                .disabled(vm.isBusy)
            }
        }
        .padding(10)
        .background(Color.rhSurface2)
        .cornerRadius(8)
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.rhGreen.opacity(0.5), lineWidth: 1))
    }

    // MARK: - FINISHED cars card (collapsed)
    @ViewBuilder
    private var finishedCarsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("FINISHED — \(finishedCars.count) TIMED")
                    .font(.caption2).foregroundColor(.rhFG2).tracking(1)
                Spacer()
            }
            VStack(spacing: 6) {
                ForEach(finishedCars) { car in
                    finishCarRow(car)
                }
            }
        }
        .rhCard()
    }

    // MARK: Car row for already-finished cars
    @ViewBuilder
    private var finishCarListCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("CARS ON STAGE").font(.caption2).foregroundColor(.rhFG2).tracking(1)
                Spacer()
                refreshButton { Task { await vm.loadStartedCars() } }
            }

            if vm.startedCars.isEmpty {
                emptyState(icon: "flag.checkered.2.crossed",
                           text: "No cars started yet.\nWaiting for start marshal to release cars.")
            } else {
                VStack(spacing: 6) {
                    ForEach(vm.startedCars) { car in
                        finishCarRow(car)
                    }
                }
            }
        }
        .rhCard()
    }

    // Used only for already-finished cars in the collapsed section
    @ViewBuilder
    private func finishCarRow(_ car: CarEntry) -> some View {
        HStack(spacing: 10) {
            Text("#\(car.carNumber)")
                .font(.system(size: 15, weight: .heavy, design: .monospaced))
                .foregroundColor(.rhFG2)
                .frame(width: 54, alignment: .leading)

            Text(car.driverName ?? "Car \(car.carNumber)")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.rhFG2)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .trailing, spacing: 2) {
                if car.isDnf?.value == true {
                    Text("DNF")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.rhAmber)
                } else {
                    Text(formatElapsed(Double(car.elapsedSeconds ?? "")))
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .foregroundColor(.rhGold)
                }
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 11))
                    .foregroundColor(.rhGreen)
            }
        }
        .padding(10)
        .background(Color.rhSurface2.opacity(0.5))
        .cornerRadius(8)
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.rhBorder.opacity(0.5), lineWidth: 1))
    }

    @ViewBuilder
    private var manualEntryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("MANUAL ENTRY").font(.caption2).foregroundColor(.rhFG2).tracking(1)
            Text("Use only if a car is not listed above.")
                .font(.system(size: 11)).foregroundColor(.rhFG2)
            HStack(spacing: 10) {
                TextField("CAR #", text: $vm.carNumber)
                    .keyboardType(.numberPad)
                    .font(.system(size: 24, weight: .bold, design: .monospaced))
                    .multilineTextAlignment(.center)
                    .foregroundColor(.rhFG)
                    .accentColor(.rhGold)
                    .autocapitalization(.allCharacters)
                    .rhField()
                    .frame(maxWidth: 100)

                Button(action: { Task { await vm.recordFF() }; resetCountdown() }) {
                    HStack(spacing: 4) {
                        Image(systemName: "flag.checkered.2.crossed")
                        Text("FINISH")
                    }
                }
                .buttonStyle(GreenButton())
                .disabled(vm.isBusy || vm.carNumber.trimmingCharacters(in: .whitespaces).isEmpty)

                Button("DNF") { Task { await vm.recordDNF() } }
                    .buttonStyle(RedButton())
                    .disabled(vm.isBusy || vm.carNumber.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .rhCard()
    }
}

// ─────────────────────────────────────────────────────────────
// MARK: - Shared sub-views
// ─────────────────────────────────────────────────────────────

struct SectionPickerCard: View {
    @ObservedObject var vm: MarshalViewModel
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("SECTION / STAGE").font(.caption2).foregroundColor(.rhFG2).tracking(1)
            if vm.sections.isEmpty {
                Text("Loading sections…").font(.caption).foregroundColor(.rhFG2)
            } else {
                Picker("Section", selection: $vm.selectedSection) {
                    Text("— Choose section —").tag(Optional<Section>(nil))
                    ForEach(vm.sections) { sec in
                        Text("\(sec.sectionCode) — \(sec.sectionName) (\(sec.distanceKm)km)")
                            .tag(Optional(sec))
                    }
                }
                .pickerStyle(.menu)
                .accentColor(.rhGold)
                .frame(maxWidth: .infinity, alignment: .leading)
                .rhField()
            }
        }
        .rhCard()
    }
}

struct ResultBanner: View {
    let message: String
    let isError: Bool
    var body: some View {
        Text(message)
            .font(.system(size: 14, weight: .semibold))
            .foregroundColor(isError ? .rhRed : .rhGreen)
            .multilineTextAlignment(.center)
            .padding(12)
            .frame(maxWidth: .infinity)
            .background((isError ? Color.rhRed : Color.rhGreen).opacity(0.12))
            .cornerRadius(10)
            .overlay(RoundedRectangle(cornerRadius: 10)
                .stroke(isError ? Color.rhRed : Color.rhGreen, lineWidth: 1))
    }
}

struct RecentTimesCard: View {
    @ObservedObject var vm: MarshalViewModel
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("RECENT TIMES").font(.caption2).foregroundColor(.rhFG2).tracking(1)
            if vm.recentTimes.isEmpty {
                Text("No times recorded yet")
                    .font(.caption).foregroundColor(.rhFG2)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 20)
            } else {
                VStack(spacing: 0) {
                    HStack {
                        Text("CAR").frame(width: 50, alignment: .leading)
                        Text("SS").frame(width: 40, alignment: .leading)
                        Text("TIME").frame(maxWidth: .infinity, alignment: .leading)
                        Text("STATUS").frame(width: 80, alignment: .trailing)
                    }
                    .font(.system(size: 10, weight: .semibold)).foregroundColor(.rhFG2)
                    .padding(.vertical, 6).padding(.horizontal, 10)
                    .background(Color.rhSurface2)

                    ForEach(vm.recentTimes) { t in
                        HStack {
                            Text("#\(t.carNumber)").fontWeight(.bold).frame(width: 50, alignment: .leading)
                            Text(t.sectionCode ?? "—").frame(width: 40, alignment: .leading)
                            Text(formatElapsed(Double(t.elapsedSeconds ?? "")))
                                .font(.system(.body, design: .monospaced)).fontWeight(.semibold)
                                .foregroundColor(.rhGold).frame(maxWidth: .infinity, alignment: .leading)
                            statusBadge(t).frame(width: 80, alignment: .trailing)
                        }
                        .font(.system(size: 13))
                        .padding(.vertical, 8).padding(.horizontal, 10)
                        .background(t.isJumpStart.value ? Color.rhRed.opacity(0.08) :
                                    t.isDnf.value ? Color.rhAmber.opacity(0.08) : Color.clear)
                        Divider().overlay(Color.rhBorder)
                    }
                }
                .background(Color.rhSurface).cornerRadius(8)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.rhBorder))
            }
        }
        .rhCard()
    }

    @ViewBuilder
    private func statusBadge(_ t: FFTime) -> some View {
        if t.isJumpStart.value {
            badge("JUMP", bg: .rhRed, fg: .white)
        } else if t.isDnf.value {
            badge("DNF", bg: .rhAmber, fg: .black)
        } else {
            badge("OK", bg: .rhGreen, fg: .black)
        }
    }

    private func badge(_ label: String, bg: Color, fg: Color) -> some View {
        Text(label).font(.system(size: 10, weight: .bold))
            .padding(.horizontal, 8).padding(.vertical, 2)
            .background(bg).foregroundColor(fg).cornerRadius(4)
    }
}

// ─────────────────────────────────────────────────────────────
// MARK: - Helpers
// ─────────────────────────────────────────────────────────────

private func refreshButton(action: @escaping () -> Void) -> some View {
    Button(action: action) {
        Image(systemName: "arrow.clockwise").font(.caption).foregroundColor(.rhGold)
    }
}

private func emptyState(icon: String, text: String) -> some View {
    VStack(spacing: 8) {
        Image(systemName: icon)
            .font(.system(size: 32)).foregroundColor(.rhFG2.opacity(0.4))
        Text(text)
            .font(.caption).foregroundColor(.rhFG2).multilineTextAlignment(.center)
    }
    .frame(maxWidth: .infinity).padding(.vertical, 24)
}
