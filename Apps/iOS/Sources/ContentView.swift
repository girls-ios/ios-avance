import SwiftUI

/// Écran principal. Ce fichier ne fait que de la présentation : toute la logique
/// (appairage, Face ID, handshake, défis, désappairage) reste dans `PhoneModel`.
struct ContentView: View {
    @EnvironmentObject private var model: PhoneModel
    @ObservedObject private var log = EventLog.shared
    @State private var showScanner = false
    @State private var showJournal = false

    var body: some View {
        NavigationStack {
            ZStack {
                BackgroundView(tint: hero.color)

                ScrollView {
                    VStack(spacing: 20) {
                        HeroCard(hero: hero)

                        if let mac = macProtectionView {
                            MacProtectionCard(info: mac)
                                .transition(.move(edge: .top).combined(with: .opacity))
                        }

                        if let code = model.pairingCode {
                            // [S4] #25 : le Mac n'enregistre l'iPhone qu'après comparaison de ce code.
                            PairingCodeCard(code: code) { model.pairingCode = nil }
                                .transition(.scale(scale: 0.9).combined(with: .opacity))
                        }

                        actionCard

                        if model.lastChallengeAt != nil || !model.hardwareBacked {
                            detailsCard
                        }

                        journalCard
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 32)
                    .animation(.spring(response: 0.5, dampingFraction: 0.8), value: model.status)
                    .animation(.spring(response: 0.5, dampingFraction: 0.8), value: model.macProtection)
                    .animation(.spring(response: 0.5, dampingFraction: 0.8), value: model.pairingCode)
                    .animation(.spring(response: 0.5, dampingFraction: 0.8), value: model.isPairingPending)
                }
                .scrollIndicators(.hidden)
            }
            .navigationTitle("ProxiLock")
            .toolbarBackground(.hidden, for: .navigationBar)
            .sensoryFeedback(.success, trigger: model.status) { _, new in new == .secured }
            .sheet(isPresented: $showScanner) {
                ScannerSheet(
                    onCode: { code in
                        showScanner = false
                        model.startPairing(qrString: code)
                    },
                    onCancel: { showScanner = false }
                )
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
        .preferredColorScheme(.dark)
    }

    // MARK: - Cartes

    private var actionCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 14) {
                if model.isPaired {
                    Button(role: .destructive) { model.unpair() } label: {
                        Label("Désappairer", systemImage: "faceid")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PillButtonStyle(color: .red, filled: false))
                } else if model.isPairingPending {
                    HStack(spacing: 12) {
                        ProgressView().tint(.white)
                        Text("QR lu. Laissez l'app ouverte près du Mac, la connexion se fait seule.")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.85))
                    }
                    Button(role: .cancel) { model.cancelPairing() } label: {
                        Label("Annuler l'appairage", systemImage: "xmark")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PillButtonStyle(color: .white, filled: false))
                } else {
                    Button { showScanner = true } label: {
                        Label("Scanner le QR du Mac", systemImage: "qrcode.viewfinder")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PillButtonStyle(color: .accentBlue, filled: true))
                }

                Label {
                    Text("L'app peut rester en arrière-plan, iPhone verrouillé dans la poche. Si vous la quittez de force, le Mac se verrouille.")
                } icon: {
                    Image(systemName: "info.circle")
                }
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.6))
            }
        }
    }

    private var detailsCard: some View {
        GlassCard {
            VStack(spacing: 12) {
                if let date = model.lastChallengeAt {
                    HStack {
                        IconBadge(systemName: "waveform.path.ecg", color: .green)
                        Text("Dernier défi")
                            .foregroundStyle(.white.opacity(0.8))
                        Spacer()
                        Text(date.formatted(date: .omitted, time: .standard))
                            .font(.system(.body, design: .monospaced).weight(.semibold))
                            .foregroundStyle(.white)
                            .contentTransition(.numericText())
                            .animation(.snappy, value: date)
                    }
                }
                if !model.hardwareBacked {
                    HStack(alignment: .top) {
                        IconBadge(systemName: "exclamationmark.triangle.fill", color: .orange)
                        Text("Pas de Secure Enclave : clé logicielle (mode test)")
                            .font(.subheadline)
                            .foregroundStyle(.orange)
                        Spacer(minLength: 0)
                    }
                }
            }
        }
    }

    private var journalCard: some View {
        GlassCard {
            DisclosureGroup(isExpanded: $showJournal) {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(log.lines.suffix(40).enumerated().reversed()), id: \.offset) { _, line in
                        Text(line)
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.75))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(.top, 10)
            } label: {
                HStack {
                    IconBadge(systemName: "list.bullet.rectangle", color: .gray)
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
            }
            .tint(.white.opacity(0.7))
        }
    }

    // MARK: - États

    private var hero: HeroState {
        switch model.status {
        case .unpaired:
            return HeroState(title: "Non appairé",
                             subtitle: "Scannez le QR affiché par l'agent Mac pour commencer.",
                             icon: "link.badge.plus", color: .accentBlue, animated: false)
        case .waitingForMac:
            return HeroState(title: "En attente du Mac",
                             subtitle: "Recherche de l'agent en Bluetooth…",
                             icon: "antenna.radiowaves.left.and.right", color: .indigo, animated: true)
        case .handshaking:
            return HeroState(title: "Connexion sécurisée",
                             subtitle: "Échange de clés et vérification des signatures…",
                             icon: "lock.rotation", color: .purple, animated: true)
        case .secured:
            return HeroState(title: "Présent",
                             subtitle: "Connecté au Mac, présence active",
                             icon: "lock.shield.fill", color: .green, animated: true)
        }
    }

    /// [D3] #13 : jamais « verrouillé » sans annonce du Mac.
    private var macProtectionView: MacProtectionInfo? {
        func time(_ t: TimeInterval) -> String {
            Date(timeIntervalSince1970: t).formatted(date: .omitted, time: .standard)
        }
        switch model.macProtection {
        case .connected:
            return nil
        case .locked(let since):
            return MacProtectionInfo(title: "Mac verrouillé", icon: "lock.fill", color: .green,
                    detail: "Verrouillé depuis \(time(since)), confirmé par le Mac. Disparaît quand le Mac est déverrouillé.")
        case .lockExpected(let since):
            return MacProtectionInfo(title: "Mac en cours de verrouillage", icon: "lock.rotation", color: .orange,
                    detail: "Lien perdu à \(time(since)) alors que le Mac était en Doute : il se verrouille seul dans les secondes qui suivent.")
        case .unreachable(let since):
            return MacProtectionInfo(title: "Mac injoignable", icon: "exclamationmark.triangle.fill", color: .red,
                    detail: "Lien coupé à \(time(since)) sans que le Mac ait commencé à se verrouiller. L'agent a peut-être été arrêté : vérifiez votre Mac.")
        }
    }
}

// MARK: - Modèles d'affichage

private struct HeroState: Equatable {
    let title: String
    let subtitle: String
    let icon: String
    let color: Color
    let animated: Bool
}

private struct MacProtectionInfo {
    let title: String
    let icon: String
    let color: Color
    let detail: String
}

private extension Color {
    static let accentBlue = Color(red: 0.30, green: 0.56, blue: 1.0)
}

// MARK: - Composants

/// Fond sombre en dégradé, teinté par la couleur de l'état courant.
private struct BackgroundView: View {
    let tint: Color

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.05, green: 0.06, blue: 0.12),
                                    Color(red: 0.02, green: 0.02, blue: 0.05)],
                           startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [tint.opacity(0.45), .clear],
                           center: .top, startRadius: 10, endRadius: 420)
                .animation(.easeInOut(duration: 0.8), value: tint)
        }
        .ignoresSafeArea()
    }
}

/// Carte translucide arrondie.
private struct GlassCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(.white.opacity(0.08), lineWidth: 1)
            )
    }
}

/// Grande carte d'état : icône animée dans des anneaux qui pulsent.
private struct HeroCard: View {
    let hero: HeroState

    var body: some View {
        VStack(spacing: 18) {
            ZStack {
                if hero.animated {
                    // Recréé à chaque changement d'état pour relancer l'animation.
                    PulseRings(color: hero.color).id(hero.title)
                }
                Circle()
                    .fill(
                        LinearGradient(colors: [hero.color, hero.color.opacity(0.6)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
                    )
                    .frame(width: 110, height: 110)
                    .shadow(color: hero.color.opacity(0.6), radius: 24)
                Image(systemName: hero.icon)
                    .font(.system(size: 46, weight: .semibold))
                    .foregroundStyle(.white)
                    .contentTransition(.symbolEffect(.replace))
            }
            .frame(height: 190)

            VStack(spacing: 6) {
                Text(hero.title)
                    .font(.system(.title, design: .rounded).weight(.bold))
                    .foregroundStyle(.white)
                    .contentTransition(.opacity)
                Text(hero.subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }
}

/// Trois anneaux qui s'élargissent autour de l'icône d'état.
private struct PulseRings: View {
    let color: Color
    @State private var pulse = false

    var body: some View {
        ZStack {
            ForEach(0..<3) { i in
                Circle()
                    .stroke(color.opacity(0.35), lineWidth: 2)
                    .frame(width: 110, height: 110)
                    .scaleEffect(pulse ? 1.0 + CGFloat(i + 1) * 0.28 : 1.0)
                    .opacity(pulse ? 0 : 0.8)
                    .animation(.easeOut(duration: 2.2).repeatForever(autoreverses: false).delay(Double(i) * 0.5),
                               value: pulse)
            }
        }
        .onAppear { pulse = true }
    }
}

/// Bandeau d'état du Mac (verrouillé, verrouillage en cours, injoignable).
private struct MacProtectionCard: View {
    let info: MacProtectionInfo

    var body: some View {
        GlassCard {
            HStack(alignment: .top, spacing: 14) {
                IconBadge(systemName: info.icon, color: info.color, size: 44)
                    .symbolEffect(.pulse, isActive: info.color != .green)
                VStack(alignment: .leading, spacing: 4) {
                    Text(info.title)
                        .font(.headline)
                        .foregroundStyle(info.color)
                    Text(info.detail)
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.7))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(info.color.opacity(0.5), lineWidth: 1.5)
        )
    }
}

/// Code à 6 chiffres, un chiffre par case.
private struct PairingCodeCard: View {
    let code: String
    let onDone: () -> Void

    var body: some View {
        GlassCard {
            VStack(spacing: 16) {
                HStack {
                    IconBadge(systemName: "checkmark.shield.fill", color: .accentBlue)
                    Text("Code d'appairage")
                        .font(.headline)
                        .foregroundStyle(.white)
                    Spacer()
                }

                // Le code arrive au format "123 456" : on n'affiche que les chiffres.
                let digits = Array(code.filter(\.isNumber))
                HStack(spacing: 8) {
                    ForEach(Array(digits.enumerated()), id: \.offset) { index, char in
                        Text(String(char))
                            .font(.system(size: 30, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 58)
                            .background(.white.opacity(0.08),
                                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(Color.accentBlue.opacity(0.5), lineWidth: 1)
                            )
                            // Petit espace au milieu (123 456) pour la lecture à voix haute.
                            .padding(.leading, index == digits.count / 2 && digits.count > 4 ? 8 : 0)
                    }
                }

                Text("Tapez ce code sur le Mac pour terminer l'appairage. Il est valable 60 s.")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.7))
                    .multilineTextAlignment(.center)

                Button(action: onDone) {
                    Label("C'est tapé sur le Mac", systemImage: "checkmark")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PillButtonStyle(color: .accentBlue, filled: true))
            }
        }
    }
}

/// Pastille ronde avec un symbole SF.
private struct IconBadge: View {
    let systemName: String
    let color: Color
    var size: CGFloat = 32

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(color.opacity(0.18), in: Circle())
    }
}

/// Bouton en forme de pilule, plein ou en contour.
private struct PillButtonStyle: ButtonStyle {
    let color: Color
    let filled: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .padding(.vertical, 14)
            .foregroundStyle(filled ? .white : color)
            .background(
                Capsule().fill(filled ? color : color.opacity(0.12))
            )
            .overlay(
                Capsule().strokeBorder(color.opacity(filled ? 0 : 0.5), lineWidth: 1)
            )
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

/// Feuille du scanner : caméra plein écran avec un cadre de visée et un bouton Fermer.
/// La lecture du QR elle-même reste dans `QRScannerView`.
private struct ScannerSheet: View {
    let onCode: (String) -> Void
    let onCancel: () -> Void
    @State private var sweep = false

    var body: some View {
        ZStack {
            QRScannerView(onCode: onCode)
                .ignoresSafeArea()

            VStack {
                HStack {
                    Spacer()
                    Button(action: onCancel) {
                        Image(systemName: "xmark")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .frame(width: 40, height: 40)
                            .background(.ultraThinMaterial, in: Circle())
                    }
                    .accessibilityLabel("Fermer")
                }
                .padding()

                Spacer()

                ZStack {
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .strokeBorder(.white.opacity(0.9), style: StrokeStyle(lineWidth: 4, dash: [40, 140]))
                        .frame(width: 250, height: 250)
                    Rectangle()
                        .fill(LinearGradient(colors: [.clear, Color.accentBlue.opacity(0.8), .clear],
                                             startPoint: .leading, endPoint: .trailing))
                        .frame(width: 220, height: 2)
                        .offset(y: sweep ? 110 : -110)
                        .animation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true), value: sweep)
                }
                .allowsHitTesting(false)

                Spacer()

                Label("Visez le QR affiché par l'agent Mac", systemImage: "qrcode")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding(.bottom, 40)
            }
        }
        .onAppear { sweep = true }
    }
}
