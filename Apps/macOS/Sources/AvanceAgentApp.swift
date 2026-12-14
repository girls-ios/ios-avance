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
        Window("Avance Agent", id: "main") {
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

struct MainView: View {
    @EnvironmentObject private var model: AgentModel
    @EnvironmentObject private var log: EventLog

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            GroupBox("État") {
                VStack(alignment: .leading, spacing: 6) {
                    Label(model.stateText, systemImage: model.menuIcon).font(.title3)
                    if model.isPaired {
                        Text(model.connectionText)
                        if let rssi = model.lastRSSI { Text("RSSI \(rssi) dBm").foregroundStyle(.secondary) }
                    }
                    if !model.hardwareBacked {
                        Text("Pas de Secure Enclave : clé logicielle").foregroundStyle(.orange)
                    }
                    ForEach(model.warnings, id: \.self) { Text("⚠️ \($0)").foregroundStyle(.orange) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            if model.isPaired {
                HStack {
                    Button("Pause 30 min…") { model.pause() }
                    Button("Désappairer l'iPhone…") { model.unpairLocally() }
                }
            } else {
                GroupBox("Appairage") {
                    PairingPanel().frame(maxWidth: .infinity)
                }
            }

            GroupBox("Journal") {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(Array(log.lines.enumerated()), id: \.offset) { index, line in
                                Text(line).font(.system(.caption, design: .monospaced)).id(index)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                    }
                    .onChange(of: log.lines.count) { _, count in
                        if count > 0 { proxy.scrollTo(count - 1, anchor: .bottom) }
                    }
                }
                .frame(minHeight: 180)
            }
        }
        .padding(20)
        .frame(minWidth: 460)
    }
}

/// [S4] #25 : saisie du code affiché sur l'iPhone.
struct PairingCodeEntry: View {
    @EnvironmentObject private var model: AgentModel
    @State private var entry = ""

    var body: some View {
        VStack(spacing: 12) {
            Text("Tapez le code affiché sur votre iPhone").font(.headline)
            TextField("123 456", text: $entry)
                .font(.system(size: 32, weight: .semibold, design: .monospaced))
                .multilineTextAlignment(.center)
                .frame(width: 200)
                .onSubmit { submit() }
            if let error = model.pairingCodeError {
                Text(error).foregroundStyle(.red)
            }
            Text("Pas de code sur votre iPhone ? Annulez : un autre iPhone a répondu au QR.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            HStack {
                Button("Annuler", role: .destructive) { model.rejectPairing() }
                Button("Valider") { submit() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(entry.filter(\.isNumber).count != 6)
            }
        }
    }

    private func submit() {
        model.submitPairingCode(entry)
        entry = ""
    }
}

/// QR valable 60 s, à scanner avec l'app iOS.
struct PairingPanel: View {
    @EnvironmentObject private var model: AgentModel

    var body: some View {
        VStack(spacing: 12) {
            if model.isAwaitingPairingCode {
                // [S4] #25 : le code s'affiche sur l'iPhone et se tape ici. Un tiers qui a vu
                // le QR ne le connaît pas, et il devrait être au clavier du Mac pour le taper.
                PairingCodeEntry()
            } else if let qr = model.qrString, let image = Self.qrImage(qr) {
                Text("Scannez ce code avec l'app Avance sur l'iPhone")
                Image(nsImage: image)
                    .interpolation(.none)
                    .resizable()
                    .frame(width: 240, height: 240)
                Text("Valable 60 secondes, une seule fois.").foregroundStyle(.secondary)
            } else {
                Button("Afficher un QR d'appairage") { model.showPairingQR() }
                    .controlSize(.large)
            }
        }
        .padding(8)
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
            localizedReason: "quitter l'agent Avance (le Mac ne sera plus verrouillé automatiquement)"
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
        Button("Ouvrir la fenêtre Avance") {
            openWindow(id: "main")
            NSApp.activate(ignoringOtherApps: true)
        }
        if model.isPaired {
            Button("Pause 30 min (mot de passe)…") { model.pause() }
        }
        Divider()
        Button("Quitter (mot de passe)…") { NSApp.terminate(nil) } // [D3] #7 : voir AgentAppDelegate
            .keyboardShortcut("q")
    }
}
