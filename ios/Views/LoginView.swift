import SwiftUI

struct LoginView: View {
    @ObservedObject var auth: AuthViewModel
    @State private var tab: LoginTab = .marshal

    // Marshal fields
    @State private var username = ""
    @State private var password = ""
    @State private var showPassword = false

    // Driver fields
    @State private var carNumber = ""
    @State private var pin = ""

    enum LoginTab: String, CaseIterable { case marshal = "Marshal", driver = "Driver" }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                // Logo
                VStack(spacing: 8) {
                    RHLogo(width: 250)
                    Text("LIVE STAGE TIMING")
                        .font(.system(size: 12, weight: .heavy))
                        .tracking(3)
                        .foregroundColor(.rhFG)
                    Text("Marshal & Driver Portal")
                        .font(.system(size: 13))
                        .foregroundColor(.rhFG2)
                }
                .padding(.top, 48)

                // Role switcher
                HStack(spacing: 0) {
                    ForEach(LoginTab.allCases, id: \.self) { t in
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) { tab = t }
                        } label: {
                            Text(t.rawValue)
                                .font(.system(size: 15, weight: tab == t ? .bold : .medium))
                                .foregroundColor(tab == t ? .rhBrand : .rhFG2)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(
                                    RoundedRectangle(cornerRadius: 11)
                                        .fill(tab == t ? Color.white : Color.clear)
                                        .shadow(color: .black.opacity(tab == t ? 0.08 : 0), radius: 2, y: 1)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(4)
                .background(Color(hex: "E4E8EF"))
                .cornerRadius(14)

                // Form card
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(tab.rawValue) sign in")
                            .font(.system(size: 20, weight: .heavy))
                            .foregroundColor(.rhFG)
                        Text(tab == .marshal ? "Record start and finish times for your stage."
                                             : "Use your temporary PIN issued before the event.")
                            .font(.system(size: 13))
                            .foregroundColor(.rhFG2)
                    }

                    if tab == .marshal { marshalFields } else { driverFields }

                    if let err = auth.error {
                        HStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                            Text(err).font(.system(size: 13))
                        }
                        .foregroundColor(.rhRed)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.rhRedLight)
                        .cornerRadius(10)
                    }

                    Button {
                        submit()
                    } label: {
                        ZStack {
                            Text("Sign in as \(tab.rawValue)").opacity(auth.isLoading ? 0 : 1)
                            if auth.isLoading { ProgressView().tint(.white) }
                        }
                    }
                    .buttonStyle(BrandButton())
                    .disabled(auth.isLoading || !canSubmit)
                    .padding(.top, 4)
                }
                .padding(20)
                .background(Color.rhSurface)
                .cornerRadius(20)
                .shadow(color: .black.opacity(0.06), radius: 6, y: 2)

                Text("Trouble signing in? Contact the event's timing control.")
                    .font(.system(size: 12))
                    .foregroundColor(.rhFG3)
                    .multilineTextAlignment(.center)

                Spacer(minLength: 24)
            }
            .padding(.horizontal, 24)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.rhBG.ignoresSafeArea())
        .onChange(of: tab) { _ in auth.error = nil }
    }

    private var canSubmit: Bool {
        tab == .marshal ? (!username.isEmpty && !password.isEmpty)
                        : (!carNumber.isEmpty && !pin.isEmpty)
    }

    private func submit() {
        if tab == .marshal {
            Task { await auth.loginMarshal(username: username, password: password) }
        } else {
            Task { await auth.loginDriver(car: carNumber, pin: pin) }
        }
    }

    // MARK: - Marshal fields
    @ViewBuilder
    private var marshalFields: some View {
        iconField(icon: "person.fill") {
            TextField("Username", text: $username)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(true)
                .textContentType(.username)
        }
        iconField(icon: "lock.fill") {
            HStack {
                Group {
                    if showPassword {
                        TextField("Password", text: $password)
                    } else {
                        SecureField("Password", text: $password)
                    }
                }
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(true)
                .textContentType(.password)
                .submitLabel(.go)
                .onSubmit { if canSubmit { submit() } }

                Button(showPassword ? "Hide" : "Show") { showPassword.toggle() }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.rhBrand)
            }
        }
    }

    // MARK: - Driver fields
    @ViewBuilder
    private var driverFields: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionLabel(text: "Car number")
            TextField("", text: $carNumber)
                .keyboardType(.numberPad)
                .font(.system(size: 28, weight: .bold, design: .monospaced))
                .multilineTextAlignment(.center)
                .foregroundColor(.rhFG)
                .rhField()
        }
        VStack(alignment: .leading, spacing: 6) {
            SectionLabel(text: "4-digit PIN")
            SecureField("", text: $pin)
                .keyboardType(.numberPad)
                .font(.system(size: 28, weight: .bold, design: .monospaced))
                .multilineTextAlignment(.center)
                .foregroundColor(.rhFG)
                .rhField()
        }
    }

    private func iconField<Content: View>(icon: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .foregroundColor(.rhFG3)
                .frame(width: 20)
            content()
                .foregroundColor(.rhFG)
        }
        .rhField()
    }
}
