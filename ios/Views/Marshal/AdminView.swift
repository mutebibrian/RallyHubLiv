import SwiftUI

struct AdminView: View {
    @State private var tab = 0
    @State private var pins: [DriverPin] = []

    // Events
    @State private var events: [EventItem] = []
    @State private var eventMsg = ""
    @State private var isSettingEvent = false

    // Generate pins
    @State private var driversCSV = ""
    @State private var genResult  = ""
    @State private var isGenerating = false

    // Add section
    @State private var asCode = ""; @State private var asName = ""
    @State private var asDist = ""; @State private var asMin  = "60"
    @State private var asLeg  = "1"; @State private var asMsg = ""

    // Add marshal
    @State private var amName = ""; @State private var amUser = ""
    @State private var amPass = ""; @State private var amRole = "marshal"
    @State private var amCP   = "flying_finish"; @State private var amMsg = ""

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                Picker("", selection: $tab) {
                    Text("Events").tag(0)
                    Text("Driver PINs").tag(1)
                    Text("Sections").tag(2)
                    Text("Marshals").tag(3)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.top, 8)

                switch tab {
                case 0: eventsTab
                case 1: pinsTab
                case 2: sectionsTab
                default: marshalsTab
                }
            }
            .padding(.bottom, 20)
        }
        .background(Color.rhBG.ignoresSafeArea())
        .onAppear { Task { await loadEvents() } }
        .onChange(of: tab) { t in
            if t == 0 { Task { await loadEvents() } }
            if t == 1 { Task { await loadPins() } }
        }
    }

    // MARK: - Events tab
    private var eventsTab: some View {
        VStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("SELECT ACTIVE EVENT").font(.caption2).foregroundColor(.rhFG2).tracking(1)
                    Spacer()
                    Button { Task { await loadEvents() } } label: {
                        Image(systemName: "arrow.clockwise").foregroundColor(.rhGold)
                    }
                }

                if !eventMsg.isEmpty {
                    Text(eventMsg)
                        .font(.caption)
                        .foregroundColor(eventMsg.hasPrefix("✅") ? .rhGreen : .red)
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.rhSurface2)
                        .cornerRadius(6)
                }

                if events.isEmpty {
                    Text("No active/upcoming events found")
                        .font(.caption).foregroundColor(.rhFG2)
                        .frame(maxWidth: .infinity, alignment: .center).padding(.vertical, 20)
                } else {
                    ForEach(events) { ev in
                        Button {
                            Task { await setActiveEvent(ev) }
                        } label: {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(ev.eventName)
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundColor(.rhFG)
                                        .multilineTextAlignment(.leading)
                                    Text(ev.status.uppercased())
                                        .font(.caption2)
                                        .foregroundColor(ev.status == "active" ? .rhGreen : .rhGold)
                                        .tracking(0.8)
                                }
                                Spacer()
                                if isSettingEvent {
                                    ProgressView().tint(.rhGold)
                                } else {
                                    Text("SET ACTIVE")
                                        .font(.caption2.weight(.bold))
                                        .foregroundColor(.rhBG)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(Color.rhGold)
                                        .cornerRadius(6)
                                }
                            }
                            .padding(10)
                            .background(Color.rhSurface2)
                            .cornerRadius(8)
                        }
                        .disabled(isSettingEvent)
                    }
                }
            }
            .padding(14)
            .rhCard()
        }
        .padding(.horizontal, 14)
    }

    // MARK: - Pins tab
    private var pinsTab: some View {
        VStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 10) {
                Text("GENERATE DRIVER PINS").font(.caption2).foregroundColor(.rhFG2).tracking(1)
                Text("One driver per line: CAR,DriverName,CoDriver,Class")
                    .font(.caption)
                    .foregroundColor(.rhFG2)
                TextEditor(text: $driversCSV)
                    .frame(height: 140)
                    .foregroundColor(.rhFG)
                    .scrollContentBackground(.hidden)
                    .background(Color.rhSurface2)
                    .cornerRadius(8)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.rhBorder))
                    .accentColor(.rhGold)
                    .font(.system(.caption, design: .monospaced))

                if !genResult.isEmpty {
                    Text(genResult).font(.caption).foregroundColor(.rhGreen)
                }

                Button("Generate PINs") {
                    Task { await generatePins() }
                }
                .buttonStyle(GoldButton())
                .disabled(isGenerating || driversCSV.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(14)
            .rhCard()

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("CURRENT DRIVER LOGINS").font(.caption2).foregroundColor(.rhFG2).tracking(1)
                    Spacer()
                    Button { Task { await loadPins() } } label: {
                        Image(systemName: "arrow.clockwise").foregroundColor(.rhGold)
                    }
                }

                if pins.isEmpty {
                    Text("No driver logins generated yet")
                        .font(.caption).foregroundColor(.rhFG2)
                        .frame(maxWidth: .infinity, alignment: .center).padding(.vertical, 20)
                } else {
                    ForEach(pins) { p in
                        HStack {
                            Text("#\(p.carNumber)")
                                .fontWeight(.bold)
                                .foregroundColor(.rhGold)
                                .frame(width: 40, alignment: .leading)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(p.driverName).font(.system(size: 13))
                                if let co = p.coDriverName, !co.isEmpty {
                                    Text("& \(co)").font(.system(size: 11)).foregroundColor(.rhFG2)
                                }
                                if let cl = p.carClass, !cl.isEmpty {
                                    Text(cl).font(.system(size: 10)).foregroundColor(.rhFG2)
                                }
                            }
                            Spacer()
                            Text(p.pin)
                                .font(.system(size: 22, weight: .bold, design: .monospaced))
                                .foregroundColor(.rhGold)
                                .tracking(4)
                        }
                        .padding(.vertical, 8)
                        Divider().overlay(Color.rhBorder)
                    }
                }
            }
            .padding(14)
            .rhCard()
        }
        .padding(.horizontal, 14)
    }

    // MARK: - Sections tab
    private var sectionsTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("ADD SECTION").font(.caption2).foregroundColor(.rhFG2).tracking(1)

            formField("Code (e.g. SS1)", text: $asCode)
            formField("Section Name", text: $asName)
            HStack(spacing: 10) {
                formField("Distance (km)", text: $asDist, keyboard: .decimalPad)
                formField("Min Time (sec)", text: $asMin, keyboard: .numberPad)
            }
            Picker("Leg", selection: $asLeg) {
                Text("Leg 1 (Friday)").tag("1")
                Text("Leg 2 (Saturday)").tag("2")
            }
            .pickerStyle(.segmented)

            if !asMsg.isEmpty {
                Text(asMsg).font(.caption).foregroundColor(.rhGreen)
            }

            Button("Add Section") {
                Task { await addSection() }
            }
            .buttonStyle(GoldButton())
        }
        .padding(14)
        .rhCard()
        .padding(.horizontal, 14)
    }

    // MARK: - Marshals tab
    private var marshalsTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("ADD MARSHAL").font(.caption2).foregroundColor(.rhFG2).tracking(1)

            formField("Full Name", text: $amName)
            formField("Username", text: $amUser, autoCapitalize: false)
            formFieldSecure("Password (default: Rally2026!)", text: $amPass)

            Picker("Role", selection: $amRole) {
                Text("Marshal").tag("marshal")
                Text("Admin").tag("admin")
            }
            .pickerStyle(.segmented)

            Picker("Checkpoint", selection: $amCP) {
                Text("Flying Finish").tag("flying_finish")
                Text("Start").tag("start")
                Text("Admin").tag("admin")
            }
            .pickerStyle(.segmented)

            if !amMsg.isEmpty {
                Text(amMsg).font(.caption).foregroundColor(.rhGreen)
            }

            Button("Add Marshal") {
                Task { await addMarshal() }
            }
            .buttonStyle(GoldButton())
        }
        .padding(14)
        .rhCard()
        .padding(.horizontal, 14)
    }

    // MARK: - Helpers
    @ViewBuilder
    private func formField(_ label: String, text: Binding<String>,
                            keyboard: UIKeyboardType = .default,
                            autoCapitalize: Bool = true) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label.uppercased()).font(.caption2).foregroundColor(.rhFG2).tracking(0.5)
            TextField("", text: text)
                .keyboardType(keyboard)
                .autocapitalization(autoCapitalize ? .words : .none)
                .foregroundColor(.rhFG)
                .accentColor(.rhGold)
                .rhField()
        }
    }

    @ViewBuilder
    private func formFieldSecure(_ label: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label.uppercased()).font(.caption2).foregroundColor(.rhFG2).tracking(0.5)
            SecureField("", text: text)
                .foregroundColor(.rhFG)
                .accentColor(.rhGold)
                .rhField()
        }
    }

    // MARK: - Actions
    private func loadEvents() async {
        do {
            let r = try await APIService.shared.listEvents()
            events = r.events ?? []
        } catch {}
    }

    private func setActiveEvent(_ ev: EventItem) async {
        isSettingEvent = true
        eventMsg = ""
        do {
            let r = try await APIService.shared.setActiveEvent(eventId: ev.id)
            if r.ok == true {
                let synced = r.sectionsSync ?? 0
                eventMsg = "✅ Active event set to \"\(r.event ?? ev.eventName)\" — \(synced) section\(synced == 1 ? "" : "s") synced"
            } else {
                eventMsg = r.error ?? "Failed to set active event"
            }
        } catch {
            eventMsg = error.localizedDescription
        }
        isSettingEvent = false
    }

    private func loadPins() async {
        do {
            let r = try await APIService.shared.listPins()
            pins = r.pins ?? []
        } catch {}
    }

    private func generatePins() async {
        isGenerating = true
        // Parse CSV: CAR,Driver,CoDriver,Class
        let lines = driversCSV.components(separatedBy: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        var drivers: [[String: String]] = []
        for line in lines {
            let parts = line.components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            if parts.count >= 2 {
                drivers.append([
                    "car_number":  parts[0],
                    "driver_name": parts[1],
                    "co_driver":   parts.count > 2 ? parts[2] : "",
                    "class":       parts.count > 3 ? parts[3] : ""
                ])
            }
        }
        do {
            let r = try await APIService.shared.generatePins(drivers: drivers)
            genResult = "✅ Generated \(r.logins?.count ?? 0) PINs"
            driversCSV = ""
            await loadPins()
        } catch {
            genResult = "Error: \(error.localizedDescription)"
        }
        isGenerating = false
    }

    private func addSection() async {
        guard !asCode.isEmpty, !asName.isEmpty else { asMsg = "Code and name required"; return }
        do {
            let r = try await APIService.shared.addSection(
                code: asCode, name: asName,
                distance: Double(asDist) ?? 0,
                minTime: Int(asMin) ?? 60,
                leg: Int(asLeg) ?? 1
            )
            if r.ok == true {
                asMsg = "✅ Section \(asCode) added"
                asCode = ""; asName = ""; asDist = ""; asMin = "60"
            } else {
                asMsg = r.error ?? "Error"
            }
        } catch {
            asMsg = error.localizedDescription
        }
    }

    private func addMarshal() async {
        guard !amName.isEmpty, !amUser.isEmpty else { amMsg = "Name and username required"; return }
        do {
            let r = try await APIService.shared.addMarshal(
                name: amName, username: amUser,
                password: amPass.isEmpty ? "Rally2026!" : amPass,
                role: amRole, cp: amCP
            )
            if r.ok == true {
                amMsg = "✅ Marshal \(amName) added"
                amName = ""; amUser = ""; amPass = ""
            } else {
                amMsg = r.error ?? "Error"
            }
        } catch {
            amMsg = error.localizedDescription
        }
    }
}
