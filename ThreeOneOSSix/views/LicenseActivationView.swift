import SwiftUI

/// Intro visual de FILADELFIA. Sin autenticación ni servidor: cualquier texto
/// (o ninguno) abre la app. Es solo diseño; la lógica real vive en la app.
struct LicenseActivationView: View {
    /// Llamado al pulsar "Entrar". El contenedor decide mostrar la app.
    var onEnter: () -> Void = {}

    @SceneStorage("selectedTab") private var lastTab = -1
    @State private var licenseKey = ""
    @FocusState private var keyFocused: Bool

    var body: some View {
        GeometryReader { area in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    Spacer(minLength: max(area.size.height * 0.10, 40))
                    // Imagen fija: el logo F de FILADELFIA (sale al instante).
                    AppLogo(size: min(area.size.width * 0.42, 168))
                        .shadow(color: AppTheme.accent(in: "login").opacity(0.45), radius: 30, y: 10)
                    Spacer(minLength: 30)
                    panel
                    Spacer(minLength: 24)
                }
                .frame(minHeight: area.size.height)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .ignoresSafeArea(.container, edges: .bottom)
        .background { AppCanvas() }
        .animation(.easeOut(duration: 0.28), value: keyFocused)
        .environment(\.appScreen, "login")
        .appDesign(in: "login")
        .tint(AppTheme.accent(in: "login"))
        .onTapGesture { keyFocused = false }
    }

    private var panel: some View {
        VStack(alignment: .center, spacing: 18) {
            VStack(alignment: .center, spacing: 6) {
                HStack(alignment: .top, spacing: 4) {
                    Text(AppDesign.text("login.title", AppTheme.appName))
                        .font(.system(size: 32, weight: .heavy))
                        .foregroundStyle(AppTheme.text(in: "login"))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Image(systemName: "sparkle")
                        .font(.system(size: 15, weight: .black))
                        .foregroundStyle(AppTheme.accent(in: "login"))
                        .offset(y: 2)
                }
                .accessibilityAddTraits(.isHeader)
                Text(AppDesign.text("login.subtitle", "Ingresa tu Key de acceso"))
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.muted(in: "login"))
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, alignment: .center)
            keyField
            enterButton
        }
        .modifier(LoginPanel(isCentered: false))
    }

    private var keyField: some View {
        HStack(spacing: 12) {
            TextField("Clave", text: $licenseKey, prompt: Text(AppDesign.text("login.placeholder", "Key")).foregroundColor(AppTheme.muted(in: "login")))
                .font(.system(.callout, design: .monospaced).weight(.semibold))
                .foregroundStyle(AppTheme.text(in: "login"))
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .minimumScaleFactor(0.6)
                .focused($keyFocused)
                .submitLabel(.go)
                .onSubmit { enter() }
                .accessibilityLabel(AppDesign.text("login.field", "Clave de acceso"))
        }
        .padding(.horizontal, 18)
        .frame(height: 58)
        .modifier(LoginField(isFocused: keyFocused))
    }

    // Botón blanco como en el vídeo (sin flecha).
    private var enterButton: some View {
        Button { enter() } label: {
            Text(AppDesign.text("login.button", "Entrar"))
                .font(.headline.weight(.heavy))
                .foregroundStyle(Color(white: 0.12))
                .frame(maxWidth: .infinity)
                .frame(height: 58)
                .background(Color.white, in: AppTheme.buttonShape(in: "login"))
        }
        .buttonStyle(.plain)
    }

    private func enter() {
        keyFocused = false
        // La app siempre abre en Home.
        lastTab = AppSection.home.rawValue
        onEnter()
    }
}

/// Rounded only at the top.
struct UnevenPanel: Shape {
    let radius: CGFloat

    func path(in rect: CGRect) -> Path {
        Path(UIBezierPath(
            roundedRect: rect, byRoundingCorners: [.topLeft, .topRight], cornerRadii: CGSize(width: radius, height: radius)
        ).cgPath)
    }
}
