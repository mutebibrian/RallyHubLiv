import SwiftUI

struct DriverStagesView: View {
    @ObservedObject var vm: DriverViewModel

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 10) {
                    SectionLabel(text: "Stage status")

                    if vm.sections.isEmpty {
                        EmptyStateView(icon: "flag.2.crossed.fill", title: "Loading stages…",
                                       message: "Stage status updates live from race control.")
                    } else {
                        // Group by leg
                        let leg1 = vm.sections.filter { ($0.leg ?? 1) == 1 }
                        let leg2 = vm.sections.filter { ($0.leg ?? 1) == 2 }

                        if !leg1.isEmpty {
                            if !leg2.isEmpty {
                                SectionLabel(text: "Leg 1", color: .rhBrand)
                                    .padding(.bottom, 2)
                            }
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                                ForEach(leg1) { sec in SectionStatusCard(section: sec) }
                            }
                        }

                        if !leg2.isEmpty {
                            SectionLabel(text: "Leg 2", color: .rhBrand)
                                .padding(.top, 6).padding(.bottom, 2)
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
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
            LinearGradient.rhBrand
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
                        Image(systemName: "flag.checkered")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(.white.opacity(0.8))
                        Text("STAGE RESULTS")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.white.opacity(0.75))
                            .tracking(2.5)
                    }
                    Text("MY PERFORMANCE")
                        .font(.system(size: 24, weight: .black))
                        .foregroundColor(.white)
                        .tracking(1)
                }
                Spacer()
                // Live indicator
                LivePill()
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
                accent: Color.rhBrand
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
                        .fill(isDnf ? Color.rhRed : isBest ? Color.rhGreen : Color.rhBrand)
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
                            .foregroundColor(isBest ? Color.rhGreen : Color.rhFG)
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
        .cornerRadius(14)
        .overlay(
            RoundedRectangle(cornerRadius: 14)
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
                    .fill(Color.rhBrand.opacity(0.1))
                    .frame(width: 80, height: 80)
                Image(systemName: "flag.checkered")
                    .font(.system(size: 34))
                    .foregroundColor(Color.rhBrand.opacity(0.5))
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
            Color.rhGreen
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
