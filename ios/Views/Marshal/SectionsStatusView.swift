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

                // Summary counts
                HStack(spacing: 10) {
                    StatTile(label: "Open", value: "\(count("open"))", color: .rhGreen)
                    StatTile(label: "Red flag", value: "\(count("red_flag"))", color: .rhAmber)
                    StatTile(label: "Closed", value: "\(count("closed"))", color: .rhRed)
                }

                // Section grid
                VStack(alignment: .leading, spacing: 10) {
                    SectionLabel(text: "Stage status")
                    Text("Tap a section to change its status")
                        .font(.system(size: 13))
                        .foregroundColor(.rhFG2)

                    if vm.sections.isEmpty {
                        EmptyStateView(icon: "flag.slash", title: "No sections yet",
                                       message: "Sections configured by the organiser will appear here.")
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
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
                    HStack(spacing: 8) {
                        Image(systemName: "megaphone.fill").foregroundColor(.rhBrand)
                        SectionLabel(text: "Send COM message")
                    }

                    TextEditor(text: $commMessage)
                        .frame(height: 90)
                        .foregroundColor(.rhFG)
                        .scrollContentBackground(.hidden)
                        .padding(8)
                        .background(Color.rhSurface2)
                        .cornerRadius(12)
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.rhBorder))
                        .accentColor(.rhBrand)

                    // Target picker
                    VStack(alignment: .leading, spacing: 4) {
                        SectionLabel(text: "Target")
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
                            .accentColor(.rhBrand)
                            .rhField()
                    }

                    // Priority
                    SectionLabel(text: "Priority")
                    Picker("Priority", selection: $commPriority) {
                        Text("Normal").tag("normal")
                        Text("🚨 Urgent").tag("urgent")
                    }
                    .pickerStyle(.segmented)

                    if !commSent.isEmpty {
                        Label(commSent, systemImage: "checkmark.circle.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.rhGreen)
                    }

                    Button("Send Message") {
                        Task { await sendComm() }
                    }
                    .buttonStyle(BrandButton())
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

    private func count(_ status: String) -> Int {
        vm.sections.filter { $0.status == status }.count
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
        commSent = "Message sent"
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
        let color = Color.statusColor(section.status)
        HStack(spacing: 0) {
            Rectangle().fill(color).frame(width: 4)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    CodeBadge(code: section.sectionCode)
                    Spacer(minLength: 4)
                    Text("\(section.distanceKm) km")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.rhFG3)
                }
                Text(section.sectionName)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.rhFG)
                    .lineLimit(1)
                StatusBadge(status: section.status)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color.rhSurface)
        .cornerRadius(12)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.rhBorder, lineWidth: 1))
        .contentShape(Rectangle())
    }
}
