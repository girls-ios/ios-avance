import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var model: PhoneModel
    @ObservedObject private var log = EventLog.shared
    @State private var showScanner = false

    var body: some View {
        NavigationStack {
            List {
                Section("État") {
                    Label(statusText, systemImage: statusIcon)
                        .foregroundStyle(statusColor)
                    if let mac = macProtectionView {
                        VStack(alignment: .leading, spacing: 4) {
                            Label(mac.title, systemImage: mac.icon)
                                .foregroundStyle(mac.color)
                            Text(mac.detail)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                    if let date = model.lastChallengeAt {
                        LabeledContent("Dernier défi", value: date.formatted(date: .omitted, time: .standard))
                    }
                    if !model.hardwareBacked {
                        Label("Pas de Secure Enclave : clé logicielle (mode test)", systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.orange)
                    }
                }

                if let code = model.pairingCode {
                    // [S4] #25 : le Mac n'enregistre l'iPhone qu'après comparaison de ce code.
                    Section("Code d'appairage") {
                        Text(code)
                            .font(.system(size: 40, weight: .semibold, design: .monospaced))
                            .frame(maxWidth: .infinity)
                        Text("Vérifiez que le Mac affiche le même code, puis confirmez sur le Mac.")
                        Button("C'est fait") { model.pairingCode = nil }
                    }
                }

                Section {
                    if model.isPaired {
                        Button("Désappairer (Face ID)", role: .destructive) { model.unpair() }
                    } else if model.isPairingPending {
                        Text("QR lu. Laissez l'app ouverte près du Mac, la connexion se fait seule.")
                        Button("Annuler l'appairage", role: .cancel) { model.cancelPairing() }
                    } else {
                        Button("Scanner le QR du Mac") { showScanner = true }
                    }
                } footer: {
                    Text("L'app peut rester en arrière-plan, iPhone verrouillé dans la poche. Si vous la quittez de force, le Mac se verrouille.")
                }

                Section("Journal") {
                    ForEach(Array(log.lines.suffix(40).enumerated().reversed()), id: \.offset) { _, line in
                        Text(line).font(.system(.caption2, design: .monospaced))
                    }
                }
            }
            .navigationTitle("Avance")
            .sheet(isPresented: $showScanner) {
                QRScannerView { code in
                    showScanner = false
                    model.startPairing(qrString: code)
                }
                .ignoresSafeArea()
            }
            .alert("Erreur", isPresented: Binding(
                get: { model.errorMessage != nil },
                set: { if !$0 { model.errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(model.errorMessage ?? "")
            }
        }
    }

    /// [D3] #13 : jamais « verrouillé » sans annonce du Mac.
    private var macProtectionView: (title: String, icon: String, color: Color, detail: String)? {
        func time(_ t: TimeInterval) -> String {
            Date(timeIntervalSince1970: t).formatted(date: .omitted, time: .standard)
        }
        switch model.macProtection {
        case .connected:
            return nil
        case .locked(let since):
            return ("Mac verrouillé", "lock.fill", .green,
                    "Verrouillé depuis \(time(since)), confirmé par le Mac. Disparaît quand le Mac est déverrouillé.")
        case .lockExpected(let since):
            return ("Mac en cours de verrouillage", "lock.rotation", .orange,
                    "Lien perdu à \(time(since)) alors que le Mac était en Doute : il se verrouille seul dans les secondes qui suivent.")
        case .unreachable(let since):
            return ("Mac injoignable", "exclamationmark.triangle.fill", .red,
                    "Lien coupé à \(time(since)) sans que le Mac ait commencé à se verrouiller. L'agent a peut-être été arrêté : vérifiez votre Mac.")
        }
    }

    private var statusText: String {
        switch model.status {
        case .unpaired: return "Non appairé"
        case .waitingForMac: return "En attente du Mac"
        case .handshaking: return "Connexion sécurisée en cours"
        case .secured: return "Connecté au Mac, présence active"
        }
    }

    private var statusIcon: String {
        switch model.status {
        case .unpaired: return "link.badge.plus"
        case .waitingForMac: return "antenna.radiowaves.left.and.right"
        case .handshaking: return "lock.rotation"
        case .secured: return "lock.shield"
        }
    }

    private var statusColor: Color {
        model.status == .secured ? .green : .secondary
    }
}
