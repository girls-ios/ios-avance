import AppKit
import AvanceCore
import CoreImage
import CoreImage.CIFilterBuiltins
import LocalAuthentication
import SwiftUI

/// Agent macOS : une fenêtre principale (ouverte au lancement, icône dans le Dock)
/// et une icône de barre de menus.
/// [E4] Aucun port réseau, aucun service XPC : la seule interface est cette UI.
@main
struct AvanceAgentApp: App {
    @NSApplicationDelegateAdaptor(AgentAppDelegate.self) private var appDelegate
    @StateObject private var model = AgentModel()
    @StateObject private var log = EventLog.shared

    var body: some Scene {
        Window("ProxiLock Agent", id: "main") {
            MainView()
                .environmentObject(model)
                .environmentObject(log)
        }
        .defaultSize(width: 520, height: 640)

        MenuBarExtra {
            MenuContent()
                .environmentObject(model)
        } label: {
            Image(systemName: model.menuIcon)
        }
    }
}

extension AgentModel {
    var stateText: String {
        guard let presence else { return isPaired ? "Démarrage…" : "Non appairé" }
        switch presence {
        case .present: return "Présent"
        case .doubt: return "Doute : verrouillage si l'iPhone ne répond pas"
        case .locked: return "Verrouillé"
        case .paused: return "En pause"
        }
    }

    var connectionText: String {
        if isSecured { return "iPhone connecté, canal chiffré" }
        if isConnected { return "Connexion en cours…" }
        return "iPhone hors de portée"
    }

    var isPausedNow: Bool {
        if case .paused = presence { return true }
        return false
    }

    var menuIcon: String {
        switch presence {
        case .present: return "lock.shield"
        case .doubt: return "exclamationmark.shield"
        case .locked: return "lock.fill"
        case .paused: return "pause.circle"
        case nil: return "iphone.slash"
        }
    }
}

// MARK: - Fenêtre principale
// Présentation seulement : chaque bouton appelle les mêmes méthodes d'`AgentModel` qu'avant.

private extension Color {
    static let accentBlue = Color(red: 0.30, green: 0.56, blue: 1.0)
}

extension AgentModel {
    /// Couleur de l'état, utilisée par le fond, l'icône et les anneaux.
    var stateColor: Color {
        switch presence {
        case .present: return .green
        case .doubt: return .orange
        case .locked: return .red
        case .paused: return .gray
        case nil: return isPaired ? .indigo : .accentBlue
        }
    }
}

struct MainView: View {
    @EnvironmentObject private var model: AgentModel
    @EnvironmentObject private var log: EventLog

    var body: some View {
        ZStack {
            MacBackground(tint: model.stateColor)

            ScrollView {
                VStack(spacing: 16) {
                    StatusHeader()

                    // Avertissements (model.warnings) masqués de la fenêtre à la demande de l'équipe :
                    // ils restent écrits dans le journal ci-dessous [I5] C-05.

                    if model.isPaired {
                        HStack(spacing: 12) {
                            if model.isPausedNow {
                                // Reprendre = sens sûr : pas de mot de passe.
                                Button { model.resumeProtection() } label: {
                                    Label("Arrêter la pause", systemImage: "play.circle.fill")
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(MacPillButtonStyle(color: .green, filled: true))
                            } else {
                                Menu {
                                    ForEach(AgentModel.pauseChoices, id: \.self) { minutes in
                                        Button("\(minutes) minutes") { model.pause(minutes: minutes) }
                                    }
                                } label: {
                                    Label("Pause…", systemImage: "pause.circle")
                                        .frame(maxWidth: .infinity)
                                }
                                .menuStyle(.button)
                                .menuIndicator(.hidden)
                                .buttonStyle(MacPillButtonStyle(color: .white, filled: false))
                            }

                            Button { model.unpairLocally() } label: {
                                Label("Désappairer l'iPhone…", systemImage: "iphone.slash")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(MacPillButtonStyle(color: .red, filled: false))
                        }
                    } else {
                        MacCard {
                            PairingPanel().frame(maxWidth: .infinity)
                        }
                    }

                    JournalCard()
                }
                .padding(20)
                .animation(.spring(response: 0.5, dampingFraction: 0.85), value: model.presence)
                .animation(.spring(response: 0.5, dampingFraction: 0.85), value: model.isPaired)
                .animation(.spring(response: 0.5, dampingFraction: 0.85), value: model.isAwaitingPairingCode)
                .animation(.spring(response: 0.5, dampingFraction: 0.85), value: model.qrString)
            }
            .scrollIndicators(.never)
        }
        .frame(minWidth: 460)
        .preferredColorScheme(.dark)
    }
}

/// En-tête : grande icône d'état, texte d'état, connexion et signal.
private struct StatusHeader: View {
    @EnvironmentObject private var model: AgentModel

    private var animated: Bool {
        switch model.presence {
        case .present, .doubt: return true
        default: return !model.isPaired ? false : model.isConnected && !model.isSecured
        }
    }

    var body: some View {
        MacCard {
            HStack(spacing: 20) {
                ZStack {
                    if animated {
                        MacPulseRings(color: model.stateColor, fast: isDoubt)
                            .id(model.menuIcon) // relance l'animation à chaque changement d'état
                    }
                    Circle()
                        .fill(LinearGradient(colors: [model.stateColor, model.stateColor.opacity(0.6)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 76, height: 76)
                        .shadow(color: model.stateColor.opacity(0.6), radius: 18)
                    Image(systemName: model.isPausedNow ? "play.fill" : model.menuIcon)
                        .font(.system(size: 32, weight: .semibold))
                        .foregroundStyle(.white)
                        .contentTransition(.symbolEffect(.replace))
                }
                .frame(width: 110, height: 110)
                .contentShape(Circle())
                // En pause, le gros bouton rond arrête la pause (sens sûr, sans mot de passe).
                .onTapGesture { if model.isPausedNow { model.resumeProtection() } }
                .help(model.isPausedNow ? "Arrêter la pause" : "")

                VStack(alignment: .leading, spacing: 6) {
                    Text(model.stateText)
                        .font(.system(.title2, design: .rounded).weight(.bold))
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)
                    if model.isPausedNow {
                        Text("Cliquez sur le rond pour arrêter la pause.")
                            .font(.footnote)
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    if model.isPaired {
                        Label(model.connectionText,
                              systemImage: model.isSecured ? "lock.shield" : "antenna.radiowaves.left.and.right")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.75))
                        if let rssi = model.lastRSSI {
                            SignalPill(rssi: rssi)
                        }
                    } else {
                        Text("Affichez un QR et scannez-le avec l'app ProxiLock sur l'iPhone.")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.75))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }

    private var isDoubt: Bool {
        if case .doubt = model.presence { return true }
        return false
    }
}

/// Barres de signal + valeur RSSI. Seuil de la présence : -80 dBm.
private struct SignalPill: View {
    let rssi: Int

    private var bars: Int {
        switch rssi {
        case (-60)...: return 4
        case (-70)...: return 3
        case (-80)...: return 2
        default: return 1
        }
    }

    var body: some View {
        HStack(spacing: 8) {
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(0..<4) { i in
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(i < bars ? (bars >= 2 ? Color.green : Color.orange) : Color.white.opacity(0.2))
                        .frame(width: 4, height: CGFloat(5 + i * 3))
                }
            }
            Text("\(rssi) dBm")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.white.opacity(0.8))
                .contentTransition(.numericText())
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(.white.opacity(0.08), in: Capsule())
        .animation(.snappy, value: rssi)
    }
}

/// Journal des étapes, défilement automatique vers la dernière ligne.
private struct JournalCard: View {
    @EnvironmentObject private var log: EventLog

    var body: some View {
        MacCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: "list.bullet.rectangle")
                        .foregroundStyle(.white.opacity(0.7))
                    Text("Journal")
                        .font(.headline)
                        .foregroundStyle(.white)
                    Spacer()
                    Text("\(log.lines.count)")
                        .font(.caption.monospacedDigit())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(.white.opacity(0.12), in: Capsule())
                        .foregroundStyle(.white.opacity(0.7))
                }
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(Array(log.lines.enumerated()), id: \.offset) { index, line in
                                Text(line)
                                    .font(.system(.caption, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.75))
                                    .id(index)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                    }
                    .onChange(of: log.lines.count) { _, count in
                        if count > 0 { proxy.scrollTo(count - 1, anchor: .bottom) }
                    }
                }
                .frame(minHeight: 160, maxHeight: 220)
                .padding(10)
                .background(.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
    }
}

/// [S4] #25 : saisie du code affiché sur l'iPhone.
struct PairingCodeEntry: View {
    @EnvironmentObject private var model: AgentModel
    @State private var entry = ""
    @State private var shake: CGFloat = 0

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "iphone.and.arrow.forward")
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(Color.accentBlue)
                .symbolEffect(.pulse)
            Text("Tapez le code affiché sur votre iPhone")
                .font(.title3.weight(.semibold))
                .foregroundStyle(.white)
            TextField("123 456", text: $entry)
                .textFieldStyle(.plain)
                .font(.system(size: 36, weight: .bold, design: .monospaced))
                .multilineTextAlignment(.center)
                .foregroundStyle(.white)
                .frame(width: 240)
                .padding(.vertical, 12)
                .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(model.pairingCodeError == nil ? Color.accentBlue.opacity(0.6) : Color.red,
                                      lineWidth: 1.5)
                )
                .modifier(ShakeEffect(animatableData: shake))
                .onSubmit { submit() }
            if let error = model.pairingCodeError {
                Label(error, systemImage: "xmark.octagon.fill")
                    .foregroundStyle(.red)
                    .transition(.opacity)
            }
            Text("Pas de code sur votre iPhone ? Annulez : un autre iPhone a répondu au QR.")
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.6))
                .multilineTextAlignment(.center)
            HStack(spacing: 12) {
                Button(role: .destructive) { model.rejectPairing() } label: {
                    Text("Annuler").frame(width: 110)
                }
                .buttonStyle(MacPillButtonStyle(color: .red, filled: false))
                Button { submit() } label: {
                    Label("Valider", systemImage: "checkmark").frame(width: 110)
                }
                .buttonStyle(MacPillButtonStyle(color: .accentBlue, filled: true))
                .keyboardShortcut(.defaultAction)
                .disabled(entry.filter(\.isNumber).count != 6)
            }
        }
        .padding(.vertical, 8)
        .onChange(of: model.pairingCodeError) { _, error in
            if error != nil { withAnimation(.default) { shake += 1 } }
        }
    }

    private func submit() {
        model.submitPairingCode(entry)
        entry = ""
    }
}

/// Petite secousse horizontale quand le code est faux.
private struct ShakeEffect: GeometryEffect {
    var animatableData: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 8 * sin(animatableData * .pi * 4), y: 0))
    }
}

/// QR valable 60 s, à scanner avec l'app iOS.
struct PairingPanel: View {
    @EnvironmentObject private var model: AgentModel
    /// Heure d'affichage du QR, pour le compte à rebours (affichage seulement :
    /// l'expiration réelle reste gérée par `PairingOffer` dans le modèle).
    @State private var qrShownAt: Date?

    var body: some View {
        VStack(spacing: 14) {
            if model.isAwaitingPairingCode {
                // [S4] #25 : le code s'affiche sur l'iPhone et se tape ici. Un tiers qui a vu
                // le QR ne le connaît pas, et il devrait être au clavier du Mac pour le taper.
                PairingCodeEntry()
                    .transition(.scale(scale: 0.95).combined(with: .opacity))
            } else if let qr = model.qrString, let image = Self.qrImage(qr) {
                Text("Scannez ce code avec l'app ProxiLock sur l'iPhone")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                Image(nsImage: image)
                    .interpolation(.none)
                    .resizable()
                    .frame(width: 240, height: 240)
                    .padding(16)
                    .background(.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .shadow(color: Color.accentBlue.opacity(0.6), radius: 24)
                    .transition(.scale(scale: 0.9).combined(with: .opacity))
                QRCountdown(shownAt: qrShownAt ?? Date())
            } else {
                Image(systemName: "qrcode")
                    .font(.system(size: 54, weight: .semibold))
                    .foregroundStyle(Color.accentBlue)
                    .padding(.top, 6)
                Text("Appairer un iPhone")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white)
                Button { model.showPairingQR() } label: {
                    Label("Afficher un QR d'appairage", systemImage: "qrcode.viewfinder")
                        .padding(.horizontal, 20)
                }
                .buttonStyle(MacPillButtonStyle(color: .accentBlue, filled: true))
            }
        }
        .padding(8)
        .onChange(of: model.qrString) { old, new in
            if new != nil, old == nil { qrShownAt = Date() }
            if new == nil { qrShownAt = nil }
        }
        .onAppear { if model.qrString != nil, qrShownAt == nil { qrShownAt = Date() } }
    }

    static func qrImage(_ text: String) -> NSImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)),
              let cgImage = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return NSImage(cgImage: cgImage, size: NSSize(width: output.extent.width, height: output.extent.height))
    }
}

/// Barre et secondes restantes sur les 60 s de validité du QR.
private struct QRCountdown: View {
    let shownAt: Date

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let remaining = max(0, 60 - Int(context.date.timeIntervalSince(shownAt)))
            let color: Color = remaining > 15 ? .accentBlue : .orange
            VStack(spacing: 6) {
                ProgressView(value: Double(remaining), total: 60)
                    .tint(color)
                    .frame(width: 240)
                    .animation(.linear(duration: 1), value: remaining)
                Text("Valable encore \(remaining) s, une seule fois.")
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(.white.opacity(0.65))
                    .contentTransition(.numericText(countsDown: true))
            }
        }
    }
}

// MARK: - Composants

/// Fond sombre en dégradé, teinté par la couleur de l'état.
private struct MacBackground: View {
    let tint: Color

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.06, green: 0.07, blue: 0.13),
                                    Color(red: 0.02, green: 0.02, blue: 0.05)],
                           startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [tint.opacity(0.40), .clear],
                           center: .topLeading, startRadius: 10, endRadius: 520)
                .animation(.easeInOut(duration: 0.8), value: tint)
        }
        .ignoresSafeArea()
    }
}

/// Carte translucide arrondie.
private struct MacCard<Content: View>: View {
    var border: Color = .white.opacity(0.08)
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(border, lineWidth: 1)
            )
    }
}

/// Anneaux qui s'élargissent autour de l'icône d'état (plus vite pendant la Doute).
private struct MacPulseRings: View {
    let color: Color
    let fast: Bool
    @State private var pulse = false

    var body: some View {
        ZStack {
            ForEach(0..<3) { i in
                Circle()
                    .stroke(color.opacity(0.4), lineWidth: 2)
                    .frame(width: 76, height: 76)
                    .scaleEffect(pulse ? 1.0 + CGFloat(i + 1) * 0.15 : 1.0)
                    .opacity(pulse ? 0 : 0.8)
                    .animation(.easeOut(duration: fast ? 1.0 : 2.2)
                                .repeatForever(autoreverses: false)
                                .delay(Double(i) * (fast ? 0.25 : 0.5)),
                               value: pulse)
            }
        }
        .onAppear { pulse = true }
    }
}

/// Bouton en forme de pilule, plein ou en contour.
private struct MacPillButtonStyle: ButtonStyle {
    let color: Color
    let filled: Bool
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .padding(.vertical, 10)
            .padding(.horizontal, 14)
            .foregroundStyle(filled ? .white : color)
            .background(Capsule().fill(filled ? color : color.opacity(0.12)))
            .overlay(Capsule().strokeBorder(color.opacity(filled ? 0 : 0.5), lineWidth: 1))
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(!isEnabled ? 0.4 : (configuration.isPressed ? 0.85 : 1))
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

/// [D3] Red team J3, issue #7 : quitter l'agent (menu, ⌘Q, Dock) coupe la protection,
/// donc on exige l'authentification du Mac (mot de passe ou Touch ID), comme pour la pause.
/// Exception : déconnexion ou extinction, où la session se ferme de toute façon.
/// Limite assumée (D3/E4) : un processus de l'utilisateur peut toujours faire `kill -9` ;
/// le LaunchAgent (KeepAlive) relance alors l'agent et l'iPhone affiche « Mac injoignable » (#13).
final class AgentAppDelegate: NSObject, NSApplicationDelegate {
    private var quitAuthorized = false
    private var sessionEnding = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willPowerOffNotification, object: nil, queue: .main
        ) { [weak self] _ in
            self?.sessionEnding = true // déconnexion, redémarrage ou extinction
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if quitAuthorized || sessionEnding { return .terminateNow }
        let context = LAContext()
        context.evaluatePolicy(
            .deviceOwnerAuthentication,
            localizedReason: "quitter l'agent ProxiLock (le Mac ne sera plus verrouillé automatiquement)"
        ) { ok, _ in
            DispatchQueue.main.async {
                guard ok else {
                    journal("Demande de fermeture de l'agent refusée : authentification non faite (D3)")
                    return
                }
                journal("Agent quitté après authentification (D3)")
                self.quitAuthorized = true
                NSApp.terminate(nil)
            }
        }
        return .terminateCancel
    }
}

struct MenuContent: View {
    @EnvironmentObject private var model: AgentModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Text(model.stateText)
        if model.isPaired { Text(model.connectionText) }
        Divider()
        Button("Ouvrir la fenêtre ProxiLock") {
            openWindow(id: "main")
            NSApp.activate(ignoringOtherApps: true)
        }
        if model.isPaired {
            if model.isPausedNow {
                Button("Arrêter la pause") { model.resumeProtection() }
            } else {
                Menu("Pause (mot de passe)") {
                    ForEach(AgentModel.pauseChoices, id: \.self) { minutes in
                        Button("\(minutes) minutes…") { model.pause(minutes: minutes) }
                    }
                }
            }
        }
        Divider()
        Button("Quitter (mot de passe)…") { NSApp.terminate(nil) } // [D3] #7 : voir AgentAppDelegate
            .keyboardShortcut("q")
    }
}
