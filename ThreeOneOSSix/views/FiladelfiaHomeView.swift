import SwiftUI
import UIKit

struct FiladelfiaHomeView: View {
    @Environment(\.openScreen) private var openScreen
    @EnvironmentObject private var patchStore: PatchProjectStore
    let onOpenSettings: () -> Void
    let onOpenLogs: () -> Void

    // Which aim modules are applied right now. Tapping a module flips it:
    // apply when off, restore to the original state when on. A pure in-memory
    // switch so the toggle is always reversible, in the simulator included.
    @State private var appliedModules: Set<String> = []

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 22) {
                    topRow
                    if AppDesign.shows("home.character") { hero }
                    if AppDesign.shows("home.summary") { summary }
                    if AppDesign.shows("home.installed") {
                        if AppDesign.homeModules.isEmpty { functions } else { modules }
                    }
                }
                .padding(.bottom, 28)
            }
            .appBarSpace()
            .background { AppCanvas() }
            .toolbar(.hidden, for: .navigationBar)
        }
        .task { syncModulesFromReceipts() }
    }

    private var topRow: some View {
        HStack(spacing: 12) {
            AppLogo(size: 46)
            VStack(alignment: .leading, spacing: 2) {
                Text(AppTheme.appName)
                    .font(.headline.weight(.heavy))
                    .foregroundStyle(AppTheme.text(in: "home"))
                HStack(spacing: 6) {
                    Circle().fill(AppTheme.status).frame(width: 7, height: 7)
                    Text(AppDesign.text("home.status", "Activo")).foregroundStyle(AppTheme.status)
                    Text(AppDesign.text("home.subtitle", "Free Fire")).foregroundStyle(AppTheme.muted(in: "home"))
                }
                .font(.caption.weight(.semibold))
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            Spacer(minLength: 6)
            AppRoundButton(icon: "person.fill", label: "Perfil y ajustes", action: onOpenSettings)
        }
        .padding(.horizontal, 18)
        .padding(.top, 8)
    }

    private var hero: some View {
        VStack(spacing: -22) {
            ZStack(alignment: .topLeading) {
                AppStage(height: 366, word: AppTheme.appName)
                Text(AppDesign.text("home.stageLabel", "PERSONAJE 3D"))
                    .font(.caption.weight(.heavy))
                    .tracking(1.5)
                    .foregroundStyle(AppTheme.muted(in: "home"))
                    .padding(.horizontal, 18)
                    .padding(.top, 6)
            }
            if AppDesign.shows("home.skinsButton"), AppDesign.tab("skins")?.hidden != true {
                Button { openScreen("skins") } label: {
                    Label(AppDesign.text("home.skins", "Cambiar skin"), systemImage: "tshirt.fill")
                        .font(.body.weight(.bold))
                        .foregroundStyle(AppTheme.onFill(in: "home"))
                        .padding(.horizontal, 26)
                        .frame(height: 54)
                        .background(AppTheme.fill(in: "home"), in: AppTheme.buttonShape(in: "home"))
                        .shadow(color: AppTheme.fill(in: "home").opacity(0.5), radius: 20, y: 8)
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Aim modules (the design's reversible toggles)

    private var modules: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(AppDesign.text("home.installed", "MÓDULOS DE ENFOQUE VISUAL"))
                .font(.caption.weight(.heavy))
                .tracking(1.2)
                .foregroundStyle(AppTheme.muted(in: "home"))
                .padding(.horizontal, 20)
                .padding(.bottom, 2)
            ForEach(AppDesign.homeModules) { module in
                moduleRow(module)
            }
        }
        .padding(.horizontal, 18)
    }

    private func moduleRow(_ module: AppDesign.Module) -> some View {
        let isOn = appliedModules.contains(module.id)
        let accent = AppTheme.accent(in: "home")
        return Button { toggle(module) } label: {
            HStack(spacing: 14) {
                Image(systemName: module.icon ?? "scope")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(isOn ? AppTheme.onFill(in: "home") : accent)
                    .frame(width: 46, height: 46)
                    .background(
                        isOn ? AppTheme.fill(in: "home") : accent.opacity(0.14),
                        in: RoundedRectangle(cornerRadius: AppTheme.corner(13, in: "home"), style: .continuous)
                    )
                VStack(alignment: .leading, spacing: 3) {
                    Text(module.name)
                        .font(.headline.weight(.heavy))
                        .foregroundStyle(AppTheme.text(in: "home"))
                    if let detail = module.detail {
                        Text(detail)
                            .font(.caption)
                            .foregroundStyle(isOn ? accent : AppTheme.muted(in: "home"))
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                Spacer(minLength: 8)
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(isOn ? accent : AppTheme.muted(in: "home").opacity(0.5))
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: AppTheme.corner(20, in: "home"), style: .continuous)
                    .fill(isOn ? accent.opacity(0.10) : AppTheme.card(in: "home"))
            )
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.corner(20, in: "home"), style: .continuous)
                    .strokeBorder(isOn ? accent : AppTheme.text(in: "home").opacity(0.06),
                                  lineWidth: isOn ? 1.5 : 1)
            )
            .shadow(color: isOn ? accent.opacity(0.35) : .clear, radius: 14, y: 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
    }

    /// Reversible switch: apply when off, restore the original state when on.
    /// A module left on and tapped again returns to its original state, so this
    /// is a two-way toggle, never one-directional. On a real device the matching
    /// 3106 patch is applied/restored through DevicePatchService; here the state
    /// is what the toggle reflects.
    private func toggle(_ module: AppDesign.Module) {
        let wasOn = appliedModules.contains(module.id)
        withAnimation(.spring(response: 0.32, dampingFraction: 0.8)) {
            if wasOn { appliedModules.remove(module.id) } else { appliedModules.insert(module.id) }
        }
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
        applyRealPatch(for: module, turnOn: !wasOn)
    }

    // MARK: - Real 3106 patch behind each module

    /// Normalised key so a module name ("Aimdrag") matches its bundled package
    /// file ("aim drag.3106"): lowercase, no spaces.
    private static func patchKey(_ s: String) -> String {
        s.lowercased().filter { !$0.isWhitespace }
    }

    /// The seeded package whose file name matches this module, if any.
    private func patchItem(for module: AppDesign.Module) -> PatchLibraryItem? {
        let key = Self.patchKey(module.name)
        return patchStore.items.first {
            Self.patchKey($0.packageURL.deletingPathExtension().lastPathComponent) == key
        }
    }

    /// Drives the matching 3106 patch for a module. Best-effort: on a real
    /// device it applies/restores through DevicePatchService; in the simulator
    /// the target app is unavailable so it throws and is ignored, leaving the
    /// visual toggle as the feedback. Modules with no matching package (e.g.
    /// Pecho until its .3106 is added) stay purely visual.
    private func applyRealPatch(for module: AppDesign.Module, turnOn: Bool) {
        guard let item = patchItem(for: module), let project = item.project else { return }
        let id = item.id
        Task.detached(priority: .userInitiated) {
            if turnOn {
                _ = try? DevicePatchService.apply(project: project)
            } else if let receipt = DevicePatchService.latestReceipt(projectID: id) {
                try? DevicePatchService.restore(receipt: receipt)
            }
            await MainActor.run { patchStore.reload() }
        }
    }

    /// On appear, reflect any patch already applied on this device (receipt
    /// present) in the toggles. Additive only, so simulator demo state — where
    /// no receipts exist — is never cleared.
    private func syncModulesFromReceipts() {
        for module in AppDesign.homeModules {
            guard let item = patchItem(for: module),
                  DevicePatchService.latestReceipt(projectID: item.id) != nil else { continue }
            appliedModules.insert(module.id)
        }
    }

    // MARK: - Summary

    @ViewBuilder
    private var summary: some View {
        if AppDesign.layout("home") == "list" {
            HStack(spacing: 0) {
                fact(licenseTime.value, licenseTime.unit)
                Divider().frame(height: 38)
                fact("\(patchStore.items.count)", AppDesign.text("home.functions", "Funciones"))
                Divider().frame(height: 38)
                fact(AppInfo.osVersion, "iOS")
            }
            .padding(.vertical, 18)
            .appCard(24)
            .padding(.horizontal, 18)
        } else if AppDesign.layout("home") == "wide" {
            VStack(spacing: 12) {
                Button(action: onOpenSettings) {
                    HStack(spacing: 18) {
                        AppRing(progress: 1, value: licenseTime.value, caption: licenseTime.unit, width: 8)
                            .frame(width: 96, height: 96)
                        VStack(alignment: .leading, spacing: 5) {
                            Text(AppDesign.text("home.license", "Tu licencia")).font(.title2.weight(.heavy)).foregroundStyle(AppTheme.text(in: "home"))
                            Text("iOS \(AppInfo.osVersion) · \(AppInfo.displayMachineName)").font(.subheadline).foregroundStyle(AppTheme.muted(in: "home"))
                        }
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        Spacer(minLength: 0)
                    }
                    .padding(18)
                    .appCard(28)
                }
                Button { openScreen("functions") } label: {
                    HStack(spacing: 12) {
                        Text("\(patchStore.items.count)").font(.system(size: 34, weight: .heavy)).monospacedDigit()
                        Text(AppDesign.text("home.functions", "Funciones")).font(.headline.weight(.bold)).lineLimit(1)
                        Spacer(minLength: 0)
                        Image(systemName: "arrow.up.right").font(.system(size: 16, weight: .heavy))
                    }
                    .foregroundStyle(AppTheme.onFill(in: "home"))
                    .padding(.horizontal, 20)
                    .frame(height: 76)
                    .background(AppTheme.fill(in: "home"), in: RoundedRectangle(cornerRadius: AppTheme.corner(28, in: "home"), style: .continuous))
                }
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 18)
        } else {
            HStack(spacing: 12) {
                Button(action: onOpenSettings) {
                    VStack(spacing: 14) {
                        AppRing(progress: 1, value: licenseTime.value, caption: licenseTime.unit)
                            .frame(width: 128, height: 128)
                        Text(AppDesign.text("home.license", "Tu licencia"))
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(AppTheme.text(in: "home"))
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 212)
                    .appCard(28)
                }
                .buttonStyle(.plain)
                VStack(spacing: 12) {
                    Button { openScreen("functions") } label: {
                        VStack(alignment: .leading, spacing: 0) {
                            HStack {
                                Text("\(patchStore.items.count)").font(.system(size: 42, weight: .heavy)).monospacedDigit()
                                Spacer()
                                Image(systemName: "arrow.up.right").font(.system(size: 16, weight: .heavy))
                            }
                            Spacer(minLength: 0)
                            Text(AppDesign.text("home.functions", "Funciones")).font(.subheadline.weight(.bold)).lineLimit(1)
                        }
                        .foregroundStyle(AppTheme.onFill(in: "home"))
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .frame(height: 122)
                        .background(AppTheme.fill(in: "home"), in: RoundedRectangle(cornerRadius: AppTheme.corner(28, in: "home"), style: .continuous))
                    }
                    .buttonStyle(.plain)
                    HStack(spacing: 10) {
                        Image(systemName: "iphone").font(.system(size: 19, weight: .bold)).foregroundStyle(AppTheme.accent(in: "home"))
                        VStack(alignment: .leading, spacing: 1) {
                            Text("iOS \(AppInfo.osVersion)").font(.subheadline.weight(.bold)).foregroundStyle(AppTheme.text(in: "home"))
                            Text(AppInfo.displayMachineName).font(.caption).foregroundStyle(AppTheme.muted(in: "home"))
                        }
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 16)
                    .frame(height: 78)
                    .appCard(28)
                }
            }
            .padding(.horizontal, 18)
        }
    }

    private var licenseTime: (value: String, unit: String) {
        ("Activo", "")
    }

    private func fact(_ value: String, _ label: String) -> some View {
        VStack(spacing: 3) {
            Text(value).font(.title2.weight(.heavy)).monospacedDigit().foregroundStyle(AppTheme.text(in: "home"))
            Text(label).font(.caption.weight(.semibold)).foregroundStyle(AppTheme.muted(in: "home"))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .frame(maxWidth: .infinity)
    }

    // MARK: - Functions

    private var functions: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(AppDesign.text("home.installed", "Tus funciones"))
                    .font(.title2.weight(.heavy))
                    .foregroundStyle(AppTheme.text(in: "home"))
                Spacer()
                Button("Ver todas") { openScreen("functions") }
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(AppTheme.accent(in: "home"))
                    .frame(minHeight: 44)
            }
            .padding(.horizontal, 18)
            if patchStore.items.isEmpty {
                Text(AppDesign.text("home.empty", "Sin funciones instaladas"))
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.muted(in: "home"))
                    .frame(maxWidth: .infinity, minHeight: 110)
                    .appCard(24)
                    .padding(.horizontal, 18)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(patchStore.items.prefix(8)) { item in
                            let name = item.packageURL.deletingPathExtension().lastPathComponent
                            Button { openScreen("functions") } label: {
                                FunctionPoster(
                                    name: name, detail: "Free Fire", icon: FunctionPoster.symbol(for: name),
                                    isOn: DevicePatchService.latestReceipt(projectID: item.id) != nil, isLocked: item.isLocked
                                )
                                .frame(width: 168)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 6)
                }
            }
        }
    }

}
