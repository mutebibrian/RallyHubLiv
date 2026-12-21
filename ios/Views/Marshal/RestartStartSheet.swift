import SwiftUI

/// Shown when the start marshal taps a car that has already started.
/// Lets them cancel that start and give the crew a new start time.
struct RestartStartSheet: View {
    let car: CarEntry
    /// (new start time "HH:mm:ss", reason, notify driver)
    let onConfirm: (String, String?, Bool) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var newTime = RestartStartSheet.nextStartMinute()
    @State private var reason: String? = nil
    @State private var notify = true
    @State private var confirming = false

    private static let reasons = ["False start", "Timing fault", "Wrong car", "Other"]

    /// First full minute that leaves the crew at least 30 seconds to get ready.
    static func nextStartMinute(from now: Date = Date()) -> Date {
        let cal = Calendar.current
        let minute = cal.dateInterval(of: .minute, for: now)?.start ?? now
        var t = minute.addingTimeInterval(60)
        if t.timeIntervalSince(now) < 30 { t = t.addingTimeInterval(60) }
        return t
    }

    private static let hms: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    private var newTimeText: String { Self.hms.string(from: newTime) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if car.hasFinished {
                        finishedNotice
                    } else {
                        restartForm
                    }
                }
                .padding(20)
            }
            .background(Color.rhBG.ignoresSafeArea())
            .navigationTitle("Car #\(car.carNumber)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(car.hasFinished ? "Close" : "Keep start") { dismiss() }
                        .foregroundColor(.rhFG2)
                }
            }
        }
        .presentationDetents([.large])
    }

    // MARK: - Car already finished

    private var finishedNotice: some View {
        VStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 40))
                .foregroundColor(.rhGreen)
            Text("Car #\(car.carNumber) has finished")
                .font(.system(size: 20, weight: .heavy))
                .foregroundColor(.rhFG)
            Text("\(car.driverName ?? "This car") started at \(car.startTimeShort) and already has a finish time, so its start can't be cancelled here. Ask an admin to correct the times.")
                .font(.system(size: 14))
                .foregroundColor(.rhFG2)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .rhCard()
    }

    // MARK: - Cancel start & set new time

    private var restartForm: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Header
            HStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 24))
                    .foregroundColor(.rhRed)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Already started")
                        .font(.system(size: 18, weight: .heavy))
                        .foregroundColor(.rhFG)
                    Text("\(car.driverName ?? "This car") started at \(car.startTimeShort). To cancel this start, give the crew a new start time.")
                        .font(.system(size: 14))
                        .foregroundColor(.rhFG2)
                }
            }

            // Reason
            VStack(alignment: .leading, spacing: 8) {
                SectionLabel(text: "Reason")
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 8)], spacing: 8) {
                    ForEach(Self.reasons, id: \.self) { r in
                        Button { reason = (reason == r) ? nil : r } label: {
                            Text(r)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(reason == r ? .rhBrand : .rhFG)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(reason == r ? Color.rhBrandLight : Color.rhSurface)
                                .cornerRadius(10)
                                .overlay(RoundedRectangle(cornerRadius: 10)
                                    .stroke(reason == r ? Color.rhBrand : Color.rhBorder, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // New start time
            VStack(alignment: .leading, spacing: 8) {
                SectionLabel(text: "New start time")
                HStack {
                    stepButton("−1 min") { newTime = newTime.addingTimeInterval(-60) }
                    Text(newTimeText)
                        .font(.system(size: 30, weight: .heavy, design: .monospaced))
                        .foregroundColor(.rhBrand)
                        .frame(maxWidth: .infinity)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    stepButton("+1 min") { newTime = newTime.addingTimeInterval(60) }
                }
                .padding(8)
                .background(Color.rhBrandLight)
                .cornerRadius(14)
                Button("Reset to next free minute") { newTime = Self.nextStartMinute() }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.rhBrand)
            }

            // Notify driver
            Toggle(isOn: $notify) {
                Text("Send the new time to the driver's app")
                    .font(.system(size: 15))
                    .foregroundColor(.rhFG)
            }
            .tint(.rhBrand)
            .rhCard()

            if confirming {
                Text("Tap again to confirm: the start at \(car.startTimeShort) will be replaced by \(newTimeText).")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.rhRed)
            }

            Button {
                if !confirming {
                    confirming = true
                } else {
                    onConfirm(newTimeText, reason, notify)
                    dismiss()
                }
            } label: {
                Text(confirming ? "Confirm new start" : "Cancel start & set new time")
            }
            .buttonStyle(RedButton())
        }
    }

    private func stepButton(_ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(.rhBrand)
                .padding(.horizontal, 10)
                .padding(.vertical, 10)
                .background(Color.white)
                .cornerRadius(10)
        }
        .buttonStyle(.plain)
    }
}
