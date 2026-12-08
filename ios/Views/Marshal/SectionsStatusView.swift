import SwiftUI

struct SectionsStatusView: View {
    @ObservedObject var vm: MarshalViewModel
    @State private var selectedForStatus: Section? = nil
    @State private var showStatusSheet = false

    // COM message
    @State private var commMessage = ""
    @State private var commTarget  = "all"
    @State private var commCar     = ""
    @State private var commPriority = "normal"
    @State private var commSent    = ""
    @State private var isSendingComm = false

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {

                // Section grid
                VStack(alignment: .leading, spacing: 10) {
                    Text("STAGE STATUS").font(.caption2).foregroundColor(.rhFG2).tracking(1)
                    Text("Tap a section to change its status")
                        .font(.caption)
                        .foregroundColor(.rhFG2)

                    if vm.sections.isEmpty {
                        Text("No sections configured yet")
                            .font(.caption)
                            .foregroundColor(.rhFG2)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.vertical, 20)
                    } else {
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                            ForEach(vm.sections) { sec in
                                SectionStatusCard(section: sec)
                                    .onTapGesture {
                                        selectedForStatus = sec
                                        showStatusSheet = true
                                    }
                            }
                        }
                    }
                }
                .rhCard()

                // COM Box sender
                VStack(alignment: .leading, spacing: 10) {
                    Text("SEND COM MESSAGE").font(.caption2).foregroundColor(.rhFG2).tracking(1)

                    TextEditor(text: $commMessage)
                        .frame(height: 90)
                        .foregroundColor(.rhFG)
                        .scrollContentBackground(.hidden)
                        .background(Color.rhSurface2)
                        .cornerRadius(8)
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.rhBorder))
                        .accentColor(.rhGold)

                    // Target picker
                    VStack(alignment: .leading, spacing: 4) {
                        Text("TARGET").font(.caption2).foregroundColor(.rhFG2).tracking(1)
                        Picker("Target", selection: $commTarget) {
                            Text("All Drivers").tag("all")
                            Text("Specific Car").tag("specific")
                        }
                        .pickerStyle(.segmented)
                    }

                    if commTarget == "specific" {
                        TextField("Car #", text: $commCar)
                            .keyboardType(.numberPad)
                            .foregroundColor(.rhFG)
                            .accentColor(.rhGold)
                            .rhField()
                    }

                    // Priority
                    Picker("Priority", selection: $commPriority) {
                        Text("Normal").tag("normal")
                        Text("🚨 Urgent").tag("urgent")
                    }
                    .pickerStyle(.segmented)

                    if !commSent.isEmpty {
                        Text(commSent)
                            .font(.caption)
                            .foregroundColor(.rhGreen)
                    }

                    Button("Send Message") {
                        Task { await sendComm() }
                    }
                    .buttonStyle(GoldButton())
                    .disabled(isSendingComm || commMessage.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                .rhCard()
            }
            .padding(14)
        }
        .background(Color.rhBG.ignoresSafeArea())
        .confirmationDialog(
            "Change status — \(selectedForStatus?.sectionName ?? "")",
            isPresented: $showStatusSheet,
            titleVisibility: .visible
        ) {
            Button("🟢 Open")       { setStatus("open") }
            Button("🚩 Red Flag")   { setStatus("red_flag") }
            Button("🔴 Closed")     { setStatus("closed") }
            Button("✅ Completed")  { setStatus("completed") }
            Button("Cancel", role: .cancel) { }
        }
    }

    private func setStatus(_ status: String) {
        guard let sec = selectedForStatus else { return }
        Task { await vm.setStatus(status, for: sec) }
    }

    private func sendComm() async {
        isSendingComm = true
        let msg = commMessage.trimmingCharacters(in: .whitespaces)
        _ = try? await APIService.shared.sendComm(
            message: msg,
            target: commTarget,
            targetCar: commTarget == "specific" ? commCar : nil,
            priority: commPriority
        )
        commMessage = ""; commCar = ""
        commSent = "✅ Message sent"
        isSendingComm = false
        Task {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            await MainActor.run { commSent = "" }
        }
    }
}

struct SectionStatusCard: View {
    let section: Section

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(section.sectionCode)
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(.rhFG)
            Text(section.sectionName)
                .font(.caption)
                .foregroundColor(.rhFG2)
                .lineLimit(1)
            StatusBadge(status: section.status)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color.statusColor(section.status).opacity(0.08))
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.statusColor(section.status).opacity(0.3), lineWidth: 1)
        )
    }
}
