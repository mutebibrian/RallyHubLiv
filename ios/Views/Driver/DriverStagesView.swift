import SwiftUI

struct DriverStagesView: View {
    @ObservedObject var vm: DriverViewModel

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("STAGE STATUS").font(.caption2).foregroundColor(.rhFG2).tracking(1)

                    if vm.sections.isEmpty {
                        Text("Loading stages…")
                            .font(.caption).foregroundColor(.rhFG2)
                            .frame(maxWidth: .infinity, alignment: .center).padding(.vertical, 24)
                    } else {
                        // Group by leg
                        let leg1 = vm.sections.filter { ($0.leg ?? 1) == 1 }
                        let leg2 = vm.sections.filter { ($0.leg ?? 1) == 2 }

                        if !leg1.isEmpty {
                            if !leg2.isEmpty {
                                Text("LEG 1").font(.caption2).foregroundColor(.rhFG2).tracking(1)
                                    .padding(.bottom, 2)
                            }
                            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                                ForEach(leg1) { sec in SectionStatusCard(section: sec) }
                            }
                        }

                        if !leg2.isEmpty {
                            Text("LEG 2").font(.caption2).foregroundColor(.rhFG2).tracking(1)
                                .padding(.top, 6).padding(.bottom, 2)
                            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                                ForEach(leg2) { sec in SectionStatusCard(section: sec) }
                            }
                        }
                    }
                }
                .rhCard()
            }
            .padding(14)
        }
        .background(Color.rhBG.ignoresSafeArea())
    }
}

// MARK: - Results Toast
private struct ResultToast: Identifiable {
    let id = UUID()
    let carNumber: String
    let section: String
    let elapsed: String
    let driverName: String
}

struct DriverResultsView: View {
    @ObservedObject var vm: DriverViewModel
    @State private var knownIDs: Set<Int> = []
    @State private var toast: ResultToast? = nil
    @State private var toastWork: DispatchWorkItem? = nil
    @State private var pollTimer: Timer? = nil

    // Best time across all results
    private var bestTime: Double? {
        let times = vm.results.compactMap { Double($0.elapsedSeconds ?? "") }.filter { $0 > 0 }
        return times.min()
    }

    private var totalKm: Double {
        vm.results.compactMap { Double($0.distanceKm ?? "") }.reduce(0, +)
    }

    var body: some View {
        ZStack(alignment: .top) {
            ScrollView {
                VStack(spacing: 0) {

                    // ── Hero header ──────────────────────────────────────
                    heroHeader

                    // ── Stats strip ──────────────────────────────────────
                    if !vm.results.isEmpty {
                        statsStrip
                    }

                    // ── Stage cards ──────────────────────────────────────
                    VStack(spacing: 12) {
                        if vm.results.isEmpty {
                            emptyState
                        } else {
                            ForEach(Array(vm.results.enumerated()), id: \.element.id) { idx, r in
                                stageCard(r, rank: idx + 1)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 16)
                    .padding(.bottom, 32)
                }
            }
            .background(Color.rhBG.ignoresSafeArea())

            // ── Toast notification ───────────────────────────────────
            if let t = toast {
                toastView(t)
                    .padding(.horizontal, 16)
                    .padding(.top, 10)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .animation(.spring(response: 0.4, dampingFraction: 0.75), value: toast?.id)
                    .zIndex(99)
            }
        }
        .onAppear {
            knownIDs = Set(vm.results.map { $0.id })
            pollTimer = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { _ in
                Task { await vm.loadResults() }
            }
        }
        .onDisappear {
            pollTimer?.invalidate(); pollTimer = nil
            toastWork?.cancel()
        }
        .onChange(of: vm.results.count) { _ in
            checkForNewResults()
        }
    }

    // ── Hero header ──────────────────────────────────────────────────────
    private var heroHeader: some View {
        ZStack(alignment: .bottomLeading) {
            // Dark gradient background
            LinearGradient(
                colors: [Color(hex: "0A0A0A"), Color(hex: "1C1C1E")],
                startPoint: .top, endPoint: .bottom
            )
            .frame(height: 110)

            // Subtle checkered pattern overlay
            HStack(spacing: 0) {
                ForEach(0..<12, id: \.self) { col in
                    VStack(spacing: 0) {
                        ForEach(0..<4, id: \.self) { row in
                            Rectangle()
                                .fill((col + row) % 2 == 0
                                    ? Color.white.opacity(0.04)
                                    : Color.clear)
                                .frame(width: 32, height: 28)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .clipped()

            HStack(alignment: .bottom, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text("🏁")
                            .font(.system(size: 20))
                        Text("STAGE RESULTS")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(Color.rhGold.opacity(0.9))
                            .tracking(2.5)
                    }
                    Text("MY PERFORMANCE")
                        .font(.system(size: 24, weight: .black))
                        .foregroundColor(.white)
                        .tracking(1)
                }
                Spacer()
                // Live indicator
                HStack(spacing: 5) {
                    Circle()
                        .fill(Color.rhGreen)
                        .frame(width: 7, height: 7)
                    Text("LIVE")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(Color.rhGreen)
                        .tracking(1.5)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color.rhGreen.opacity(0.15))
                .cornerRadius(20)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
    }

    // ── Stats strip ──────────────────────────────────────────────────────
    private var statsStrip: some View {
        HStack(spacing: 0) {
            statCell(
                label: "STAGES",
                value: "\(vm.results.filter { !$0.isDnf.value }.count)",
                icon: "flag.checkered",
                accent: Color.rhGold
            )
            Divider().frame(height: 36).overlay(Color.rhBorder)
            statCell(
                label: "BEST TIME",
                value: bestTime.map { formatElapsed($0) } ?? "—",
                icon: "stopwatch",
                accent: Color.rhGreen
            )
            Divider().frame(height: 36).overlay(Color.rhBorder)
            statCell(
                label: "TOTAL KM",
                value: totalKm > 0 ? String(format: "%.1f", totalKm) : "—",
                icon: "road.lanes",
                accent: Color.rhBlue
            )
            Divider().frame(height: 36).overlay(Color.rhBorder)
            statCell(
                label: "DNF",
                value: "\(vm.results.filter { $0.isDnf.value }.count)",
                icon: "xmark.circle",
                accent: Color.rhRed
            )
        }
        .background(Color.rhSurface)
        .overlay(Rectangle().frame(height: 1).foregroundColor(Color.rhBorder), alignment: .bottom)
    }

    @ViewBuilder
    private func statCell(label: String, value: String, icon: String, accent: Color) -> some View {
        VStack(spacing: 3) {
            Image(systemName: icon)
                .font(.system(size: 13))
                .foregroundColor(accent)
            Text(value)
                .font(.system(size: 16, weight: .black, design: .monospaced))
                .foregroundColor(Color.rhFG)
            Text(label)
                .font(.system(size: 9, weight: .semibold))
                .foregroundColor(Color.rhFG2)
                .tracking(0.8)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
    }

    // ── Stage card ───────────────────────────────────────────────────────
    @ViewBuilder
    private func stageCard(_ r: FFTime, rank: Int) -> some View {
        let isBest = !r.isDnf.value && bestTime != nil
            && Double(r.elapsedSeconds ?? "") == bestTime
        let isDnf = r.isDnf.value
        let isJump = r.isJumpStart.value

        VStack(spacing: 0) {
            // Top strip: SS code + stage name + status badge
            HStack(alignment: .center, spacing: 10) {
                // SS badge
                ZStack {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(isDnf ? Color.rhRed : isBest ? Color.rhGreen : Color(hex: "1C1C1E"))
                        .frame(width: 54, height: 54)
                    VStack(spacing: 1) {
                        Text("SS")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(.white.opacity(0.6))
                        Text(r.sectionCode?.replacingOccurrences(of: "SS", with: "") ?? "—")
                            .font(.system(size: 22, weight: .black, design: .monospaced))
                            .foregroundColor(.white)
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(r.sectionName ?? "Special Stage")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(Color.rhFG)
                        .lineLimit(1)

                    HStack(spacing: 6) {
                        StatusBadge(status: r.secStatus ?? "completed")
                        if let km = r.distanceKm, !km.isEmpty {
                            Text("\(km) km")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(Color.rhFG2)
                        }
                        if isBest {
                            HStack(spacing: 3) {
                                Image(systemName: "bolt.fill")
                                    .font(.system(size: 9))
                                Text("BEST")
                                    .font(.system(size: 9, weight: .black))
                            }
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Color.rhGreen)
                            .foregroundColor(.white)
                            .cornerRadius(4)
                        }
                    }
                }

                Spacer()

                // Time / DNF
                VStack(alignment: .trailing, spacing: 2) {
                    if isDnf {
                        Text("DNF")
                            .font(.system(size: 20, weight: .black))
                            .foregroundColor(Color.rhRed)
                        Text("Did not finish")
                            .font(.system(size: 9))
                            .foregroundColor(Color.rhFG2)
                    } else {
                        Text(formatElapsed(Double(r.elapsedSeconds ?? "") ?? 0))
                            .font(.system(size: 20, weight: .black, design: .monospaced))
                            .foregroundColor(isBest ? Color.rhGreen : Color.rhGold)
                        Text("elapsed")
                            .font(.system(size: 9))
                            .foregroundColor(Color.rhFG2)
                    }
                }
            }
            .padding(14)

            // Warning strip
            if isJump {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 11))
                    Text("JUMP START PENALTY FLAGGED")
                        .font(.system(size: 11, weight: .bold))
                        .tracking(0.5)
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
                .background(Color.rhRed)
            }
        }
        .background(Color.rhSurface)
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(isBest ? Color.rhGreen.opacity(0.6) :
                        isDnf  ? Color.rhRed.opacity(0.4)   :
                        Color.rhBorder, lineWidth: isBest ? 1.5 : 1)
        )
        .shadow(color: isBest ? Color.rhGreen.opacity(0.12) : Color.black.opacity(0.05),
                radius: isBest ? 8 : 4, y: 2)
    }

    // ── Empty state ──────────────────────────────────────────────────────
    private var emptyState: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(Color.rhGold.opacity(0.1))
                    .frame(width: 80, height: 80)
                Image(systemName: "flag.checkered")
                    .font(.system(size: 34))
                    .foregroundColor(Color.rhGold.opacity(0.5))
            }
            Text("No Results Yet")
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(Color.rhFG)
            Text("Your stage times will appear here\nas you complete each special stage.")
                .font(.system(size: 13))
                .foregroundColor(Color.rhFG2)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
    }

    // ── Toast ────────────────────────────────────────────────────────────
    @ViewBuilder
    private func toastView(_ t: ResultToast) -> some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(Color.rhGreen).frame(width: 36, height: 36)
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 16))
                    .foregroundColor(.white)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Car #\(t.carNumber) completed \(t.section)")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.white)
                Text("Time: \(t.elapsed)")
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(.white.opacity(0.8))
            }
            Spacer()
            Button { withAnimation { toast = nil } } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(.white.opacity(0.6))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(
            LinearGradient(colors: [Color(hex: "0E6B3A"), Color(hex: "16A34A")],
                           startPoint: .leading, endPoint: .trailing)
        )
        .cornerRadius(14)
        .shadow(color: Color.black.opacity(0.25), radius: 10, y: 4)
    }

    // ── New result detection ─────────────────────────────────────────────
    private func checkForNewResults() {
        for r in vm.results {
            if !knownIDs.contains(r.id) {
                knownIDs.insert(r.id)
                let elapsed = formatElapsed(Double(r.elapsedSeconds ?? "") ?? 0)
                withAnimation {
                    toast = ResultToast(
                        carNumber: r.carNumber,
                        section: r.sectionCode ?? "SS",
                        elapsed: elapsed,
                        driverName: ""
                    )
                }
                toastWork?.cancel()
                let work = DispatchWorkItem { withAnimation { toast = nil } }
                toastWork = work
                DispatchQueue.main.asyncAfter(deadline: .now() + 6, execute: work)
                break
            }
        }
    }
}

struct DriverCommsView: View {
    @ObservedObject var vm: DriverViewModel
    @State private var confirmAction: ComAction? = nil
    @State private var sending = false
    @State private var sentMsg = ""

    enum ComAction: Identifiable {
        case overtake, sos, danger, okQuit
        var id: Int { switch self { case .overtake: return 0; case .sos: return 1; case .danger: return 2; case .okQuit: return 3 } }
        var title: String { switch self { case .overtake: return "OVERTAKE"; case .sos: return "SOS"; case .danger: return "DANGER"; case .okQuit: return "OK / QUIT" } }
        var subtitle: String { switch self { case .overtake: return "REQUEST TO PASS"; case .sos: return "EMERGENCY ONLY"; case .danger: return "HAZARD AHEAD"; case .okQuit: return "ALL CLEAR / CANCEL" } }
        var icon: String { switch self { case .overtake: return "forward.fill"; case .sos: return "plus"; case .danger: return "exclamationmark.triangle.fill"; case .okQuit: return "checkmark" } }
        var color: Color { switch self { case .overtake: return Color(red:0.18,green:0.32,blue:0.78); case .sos: return Color(red:0.65,green:0.10,blue:0.10); case .danger: return Color(red:0.78,green:0.44,blue:0.10); case .okQuit: return Color(red:0.18,green:0.46,blue:0.18) } }
        var priority: String { switch self { case .sos, .danger: return "urgent"; default: return "normal" } }
        var message: String { switch self { case .overtake: return "OVERTAKE REQUEST"; case .sos: return "SOS — EMERGENCY"; case .danger: return "DANGER — HAZARD AHEAD"; case .okQuit: return "OK / QUIT — ALL CLEAR" } }
    }

    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 0) {
                // Status bar
                HStack {
                    Circle().fill(Color.green).frame(width: 8, height: 8)
                    Text("COM PANEL ACTIVE").font(.system(size: 11, weight: .semibold)).foregroundColor(.green).tracking(1)
                    Spacer()
                    if !sentMsg.isEmpty {
                        Text(sentMsg).font(.system(size: 11)).foregroundColor(.green)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Color.black)

                // 2×2 grid
                let btnH = (geo.size.height - 40) / 2
                VStack(spacing: 3) {
                    HStack(spacing: 3) {
                        comButton(.overtake, height: btnH)
                        comButton(.sos,      height: btnH)
                    }
                    HStack(spacing: 3) {
                        comButton(.danger,   height: btnH)
                        comButton(.okQuit,   height: btnH)
                    }
                }
                .background(Color.black)
            }
        }
        .background(Color.black.ignoresSafeArea())
        .alert(item: $confirmAction) { action in
            Alert(
                title: Text(action.title),
                message: Text("Send \"\(action.message)\" to Race Control?"),
                primaryButton: .destructive(Text("SEND")) {
                    Task { await sendCom(action) }
                },
                secondaryButton: .cancel()
            )
        }
    }

    @ViewBuilder
    private func comButton(_ action: ComAction, height: CGFloat) -> some View {
        Button { confirmAction = action } label: {
            ZStack {
                action.color.ignoresSafeArea()
                VStack(spacing: 16) {
                    ZStack {
                        Circle()
                            .fill(Color.white.opacity(0.2))
                            .frame(width: 72, height: 72)
                        Image(systemName: action.icon)
                            .font(.system(size: 30, weight: .bold))
                            .foregroundColor(.white)
                    }
                    VStack(spacing: 4) {
                        Text(action.title)
                            .font(.system(size: 20, weight: .heavy))
                            .foregroundColor(.white)
                            .tracking(1)
                        Text(action.subtitle)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.white.opacity(0.8))
                            .tracking(0.5)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .cornerRadius(6)
        }
        .disabled(sending)
    }

    private func sendCom(_ action: ComAction) async {
        sending = true
        do {
            _ = try await APIService.shared.sendComm(
                message: action.message,
                target: "all",
                targetCar: nil,
                priority: action.priority
            )
            sentMsg = "✓ \(action.title) sent"
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { sentMsg = "" }
        } catch {}
        sending = false
    }
}
