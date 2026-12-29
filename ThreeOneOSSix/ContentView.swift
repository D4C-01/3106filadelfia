import SwiftUI
import UIKit

struct ContentView: View {
    @Environment(\.appLanguage) private var language
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @EnvironmentObject private var patchDraftCoordinator: PatchDraftCoordinator
    @EnvironmentObject private var patchStore: PatchProjectStore
    @EnvironmentObject private var repositoryStore: PackageRepositoryStore
    @State private var tabNavigation: AppTabNavigationState
    // Brings the same tab back when iOS unloads the app in the background.
    @SceneStorage("selectedTab") private var lastTab = -1
    @State private var showSettings = false
    @State private var showLogs = false
    @State private var showAppGroupAlert = false
    @State private var showUnlockSheet = false
    @StateObject private var scanCoordinator = ScanCoordinator()
    @EnvironmentObject private var appState: AppState

    init() {
        AppDesign.applyToNavigationBar()
#if targetEnvironment(simulator)
        let arguments = ProcessInfo.processInfo.arguments
        let initialTab: Int
        if arguments.contains("--simulate-new-tab")
            || arguments.contains("--simulate-sources-tab")
            || arguments.contains("--simulate-installed-tab")
            || arguments.contains("--simulate-patch-tab")
            || arguments.contains("--simulate-features-tab") {
            initialTab = 0
        } else if arguments.contains("--simulate-files-tab") {
            initialTab = 4
        } else if arguments.contains("--simulate-search-tab") {
            initialTab = 5
        } else if arguments.contains("--simulate-cleaner-tab") {
            initialTab = 6
        } else if arguments.contains("--simulate-wallpaper-tab") {
            initialTab = 7
        } else {
            initialTab = 0
        }
        _tabNavigation = State(initialValue: AppTabNavigationState(selectedTab: initialTab))
        _showSettings = State(
            initialValue: arguments.contains("--simulate-settings")
        )
#else
        _tabNavigation = State(initialValue: AppTabNavigationState())
#endif
    }

    var body: some View {
        Group {
            if horizontalSizeClass == .regular {
                regularLayout
            } else {
                compactLayout
            }
        }
        .tint(AppTheme.accent)
        .appDesign()
        .imageScale(.small)
        .onChange(of: patchDraftCoordinator.request?.id) { requestID in
            if requestID != nil { tabNavigation.select(AppSection.installed.rawValue) }
        }
        .onChange(of: patchDraftCoordinator.importRequest?.id) { requestID in
            if requestID != nil { tabNavigation.select(AppSection.installed.rawValue) }
        }
        .onAppear {
            if visibleTabs.contains(where: { $0.rawValue == lastTab }) {
                tabNavigation.select(lastTab)
            } else if AppDesign.current.tabs != nil, let first = visibleTabs.first {
                tabNavigation.select(first.rawValue)
            }
            tabNavigation.reconcileSelection(with: featureVisibility)
#if !targetEnvironment(simulator)
            if SandboxAccess.needsWorseQuery, SandboxAccess.appGroup == nil {
                showAppGroupAlert = true
            }
#endif
        }
        .onChange(of: tabNavigation.selectedTab) { lastTab = $0 }
        .alert(language.text("appgroup.title"), isPresented: $showAppGroupAlert) {
            Button(language.text("common.ok")) {}
        } message: {
            Text(language.text("appgroup.message"))
        }
        .environmentObject(scanCoordinator)
        .sheet(isPresented: $showSettings) { SettingsView().appDesign(in: "settings") }
        .sheet(isPresented: $showLogs) { LogView() }
        .sheet(isPresented: $scanCoordinator.isPresented) {
            ScanProgressSheet()
                .environmentObject(scanCoordinator)
                .environment(\.appLanguage, language)
        }
        .overlay(alignment: .bottom) {
            if scanCoordinator.isRunning && !scanCoordinator.isPresented {
                ScanRunningBanner()
                    .environmentObject(scanCoordinator)
                    .environment(\.appLanguage, language)
            }
        }
        .overlay(alignment: .top) {
            // Kernel devices need a ran-once-per-launch unlock. The banner is
            // top-aligned so it reads before any list content, and only shows
            // while the chain has not succeeded — a settled failure stays
            // visible through the Unlock screen rather than nagging here.
            if appState.needsUnlock {
                // A NavigationLink here did nothing: this overlay lives
                // outside the TabView / NavigationSplitView, so there is no
                // navigation container to push into. The banner looked
                // tappable and swallowed every tap (3.2.7–3.2.8-34 beta).
                Button {
                    showUnlockSheet = true
                } label: {
                    UnlockBanner()
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 12)
                .padding(.top, 6)
            }
        }
        .sheet(isPresented: $showUnlockSheet) {
            NavigationStack {
                UnlockView()
            }
        }
        .patchStorePresentation(patchStore)
        .repositoryStorePresentation(repositoryStore, patchStore: patchStore)
    }

    private var compactLayout: some View {
        let bar = AppTabBar(
            items: visibleTabs.map { .init(id: $0.rawValue, screen: $0.designID ?? "", title: title(of: $0), icon: icon(of: $0)) },
            selection: tabSelection
        )
        return TabView(selection: tabSelection) {
            ForEach(visibleTabs) { section in
                sectionContent(section)
                    .toolbar(.hidden, for: .tabBar)
                    .tag(section.rawValue)
            }
        }
        .overlay(alignment: AppTabBar.style == .rail ? .leading : .bottom) { bar.ignoresSafeArea(.keyboard) }
        .ignoresSafeArea(.keyboard, edges: .bottom)
    }

    private var regularLayout: some View {
        NavigationSplitView {
            List {
                ForEach(visibleTabs) { section in
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            tabNavigation.select(section.rawValue)
                        }
                    } label: {
                        Label(title(of: section), systemImage: icon(of: section))
                            .fontWeight(section.rawValue == tabNavigation.selectedTab ? .semibold : .regular)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(
                        section.rawValue == tabNavigation.selectedTab
                            ? AppTheme.accent.opacity(0.14)
                            : Color.clear
                    )
                    .accessibilityAddTraits(
                        section.rawValue == tabNavigation.selectedTab ? .isSelected : []
                    )
                }
            }
            .navigationTitle(Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "FILADELFIA")
            .navigationSplitViewColumnWidth(min: 210, ideal: 240, max: 300)
        } detail: {
            sectionContent(selectedVisibleSection)
                .id(selectedVisibleSection.rawValue)
        }
        .navigationSplitViewStyle(.balanced)
    }

    private func sectionContent(_ section: AppSection) -> some View {
        let screen = section.designID ?? ""
        return sectionView(section)
            .appDesign(in: screen)
            .tint(AppTheme.accent(in: screen))
            .environment(\.appScreen, screen)
            .environment(\.openScreen) { name in
                if let section = visibleTabs.first(where: { $0.designID == name }) { tabNavigation.select(section.rawValue) }
            }
    }

    @ViewBuilder
    private func sectionView(_ section: AppSection) -> some View {
        switch section {
        case .home:
            FiladelfiaHomeView(
                onOpenSettings: openSettings,
                onOpenLogs: openLogs
            )
        case .new:
            RepositoryNewView(
                onOpenSettings: openSettings,
                onOpenLogs: openLogs
            )
        case .sources:
            // Pestaña "Visual" del diseño del cliente (vídeo): módulos visuales con toggle reversible.
            VisualModulesView(onOpenSettings: openSettings)
        case .installed:
            // Pestaña "Info" del diseño del cliente (vídeo): about / build / estado de licencia.
            InfoAboutView(onOpenSettings: openSettings)
        case .files:
            AppDataBrowserView(
                tabSession: filesTabSession,
                onOpenSettings: openSettings,
                onOpenLogs: openLogs
            )
        case .search:
            RepositorySearchView(
                onOpenSettings: openSettings,
                onOpenLogs: openLogs
            )
        case .cleaner:
            CleanerView(onOpenSettings: openSettings)
        case .backup:
            BackupTabView()
        case .wallpapers:
            // Pestaña "Ajustes" del diseño del cliente (vídeo): tarjetas de estado.
            AjustesStatusView(onOpenSettings: openSettings)
        }
    }

    private var visibleTabs: [AppSection] {
        AppDesign.arrange(featureVisibility.visibleSections, id: \.designID)
    }

    private func title(of section: AppSection) -> String {
        guard let title = AppDesign.tab(section.designID)?.title, !title.isEmpty else {
            return language.text(section.titleKey)
        }
        return title
    }

    private func icon(of section: AppSection) -> String {
        guard let icon = AppDesign.tab(section.designID)?.icon, UIImage(systemName: icon) != nil else {
            return section.systemImage
        }
        return icon
    }

    private var tabSelection: Binding<Int> {
        Binding(
            get: { tabNavigation.selectedTab },
            set: { tabNavigation.select($0) }
        )
    }

    private var filesTabSession: Binding<FilesTabSession> {
        Binding(
            get: { tabNavigation.filesTabs },
            set: { tabNavigation.setFilesTabs($0) }
        )
    }

    private var featureVisibility: FeatureVisibility {
        FeatureVisibility(
            selectedSections: [.home, .sources, .wallpapers, .installed],
            wallpapersSupported: WallpaperFeatureSupportPolicy.isSupported(
                major: AppInfo.versionTuple.major
            ),
            developerModeEnabled: true
        )
    }

    private var selectedVisibleSection: AppSection {
        let selected = AppSection(rawValue: tabNavigation.selectedTab)
        return selected.flatMap {
            featureVisibility.isVisible($0) ? $0 : nil
        } ?? .home
    }

    private func openSettings() {
        showSettings = true
    }

    private func openLogs() {
        showLogs = true
    }
}

private extension AppSection {
    /// How design.json calls this tab.
    var designID: String? {
        switch self {
        case .home: return "home"
        case .sources: return "social"
        case .wallpapers: return "skins"
        case .installed: return "functions"
        default: return nil
        }
    }
}

// MARK: - Pestañas del diseño del cliente (vídeo): Visual / Ajustes / Info
// Son las pantallas tal como salen en el vídeo del cliente. El prototipo del
// vídeo las muestra como pantallas propias; aquí reemplazan a Redes/Skins/
// Funciones en esas tres tabs. La lógica real de la 3106 sigue en el proyecto.

/// Cabecera de marca compartida por las pestañas secundarias.
private struct BrandTabHeader: View {
    let onProfile: () -> Void
    @Environment(\.appScreen) private var screen

    var body: some View {
        HStack(spacing: 12) {
            AppLogo(size: 44)
            Text(AppTheme.appName)
                .font(.title2.weight(.heavy))
                .foregroundStyle(AppTheme.text(in: screen))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 6)
            AppRoundButton(icon: "person.fill", label: "Perfil y ajustes", action: onProfile)
        }
        .padding(.horizontal, 18)
        .padding(.top, 8)
    }
}

/// Fila-interruptor reversible: tocar activa, volver a tocar regresa al original.
private struct FeatureToggleRow: View {
    let title: String
    let subtitle: String
    @Binding var isOn: Bool
    @Environment(\.appScreen) private var screen

    var body: some View {
        let accent = AppTheme.accent(in: screen)
        Button {
            withAnimation(.spring(response: 0.32, dampingFraction: 0.8)) { isOn.toggle() }
            UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
        } label: {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.headline.weight(.heavy))
                        .foregroundStyle(AppTheme.text(in: screen))
                    Text(isOn ? "Activado" : subtitle)
                        .font(.caption)
                        .foregroundStyle(isOn ? accent : AppTheme.muted(in: screen))
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                Spacer(minLength: 8)
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(isOn ? accent : AppTheme.muted(in: screen).opacity(0.5))
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: AppTheme.corner(20, in: screen), style: .continuous)
                    .fill(isOn ? accent.opacity(0.10) : AppTheme.card(in: screen))
            )
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.corner(20, in: screen), style: .continuous)
                    .strokeBorder(isOn ? accent : AppTheme.text(in: screen).opacity(0.06),
                                  lineWidth: isOn ? 1.5 : 1)
            )
            .shadow(color: isOn ? accent.opacity(0.35) : .clear, radius: 14, y: 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
    }
}

/// Tarjeta de estado (solo lectura): título + detalle.
private struct StatusCard: View {
    let title: String
    let detail: String
    @Environment(\.appScreen) private var screen

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline.weight(.heavy))
                    .foregroundStyle(AppTheme.text(in: screen))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(AppTheme.muted(in: screen))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .appCard(20)
    }
}

/// Pestaña "Visual": módulos visuales con interruptor reversible (FOV / Crosshair / Bordes).
struct VisualModulesView: View {
    let onOpenSettings: () -> Void
    @State private var fov = false
    @State private var crosshair = false
    @State private var edges = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 12) {
                BrandTabHeader(onProfile: onOpenSettings)
                Text("MÓDULOS VISUALES")
                    .font(.caption.weight(.heavy)).tracking(1.2)
                    .foregroundStyle(AppTheme.muted(in: "social"))
                    .padding(.horizontal, 20).padding(.top, 6)
                Group {
                    FeatureToggleRow(title: "Indicador de Campo (FOV)", subtitle: "Tocar para activar", isOn: $fov)
                    FeatureToggleRow(title: "Mira Central (Crosshair)", subtitle: "Tocar para activar", isOn: $crosshair)
                    FeatureToggleRow(title: "Resaltado de Bordes", subtitle: "Tocar para activar", isOn: $edges)
                }
                .padding(.horizontal, 18)
            }
            .padding(.bottom, 28)
        }
        .appBarSpace()
        .background { AppCanvas() }
    }
}

/// Pestaña "Ajustes": tarjetas de estado (Respuesta Táctil / Fondo Ambiental / Estado de Licencia).
struct AjustesStatusView: View {
    let onOpenSettings: () -> Void

    private let licenseDetail = "Acceso verificado correctamente." 

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 12) {
                BrandTabHeader(onProfile: onOpenSettings)
                Text("AJUSTES")
                    .font(.caption.weight(.heavy)).tracking(1.2)
                    .foregroundStyle(AppTheme.muted(in: "skins"))
                    .padding(.horizontal, 20).padding(.top, 6)
                Group {
                    StatusCard(title: "Respuesta Táctil", detail: "Hundimiento físico Liquid Glass activado.")
                    StatusCard(title: "Fondo Ambiental", detail: "Efecto Medusa Blur blanco activo.")
                    StatusCard(title: "Estado de Licencia", detail: licenseDetail)
                }
                .padding(.horizontal, 18)
            }
            .padding(.bottom, 28)
        }
        .appBarSpace()
        .background { AppCanvas() }
    }
}

/// Pestaña "Info": about del prototipo (UI / Versión de Build / Estado de Licencia).
struct InfoAboutView: View {
    let onOpenSettings: () -> Void

    private let licenseDetail = "Acceso verificado correctamente." 

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 12) {
                BrandTabHeader(onProfile: onOpenSettings)
                Text("INFO")
                    .font(.caption.weight(.heavy)).tracking(1.2)
                    .foregroundStyle(AppTheme.muted(in: "functions"))
                    .padding(.horizontal, 20).padding(.top, 6)
                Group {
                    StatusCard(title: "\(AppTheme.appName) UI Prototype", detail: "Interfaz visual de demostración creada en SwiftUI.")
                    StatusCard(title: "Versión de Build", detail: "v2.0.0 — Character Preview Edition")
                    StatusCard(title: "Estado de Licencia", detail: licenseDetail)
                }
                .padding(.horizontal, 18)
            }
            .padding(.bottom, 28)
        }
        .appBarSpace()
        .background { AppCanvas() }
    }
}
