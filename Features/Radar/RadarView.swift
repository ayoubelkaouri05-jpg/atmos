import SwiftUI

struct RadarView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        RadarScreen(player: RadarPlayer(service: model.radar))
    }
}

private struct RadarScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.scenePhase) private var scenePhase
    @State private var player: RadarPlayer
    @State private var recenter = 0

    init(player: RadarPlayer) { _player = State(initialValue: player) }

    var body: some View {
        RadarMap(center: model.snapshot?.place.coordinate,
                 showsUser: model.locationStatus == .authorizedWhenInUse || model.locationStatus == .authorizedAlways,
                 host: player.host,
                 radarFrame: player.frame,
                 service: player.service,
                 viewport: player.viewport,
                 recenter: recenter,
                 isDark: palette.isDark)
            .ignoresSafeArea(edges: .top)
            .accessibilityLabel("Carte des précipitations")
            .overlay(alignment: .topTrailing) {
                if model.snapshot != nil {
                    Button { recenter += 1 } label: {
                        Image(systemName: "scope")
                            .font(.title3)
                            .frame(width: 48, height: 48)
                            .background(palette.surface, in: Circle())
                            .overlay(Circle().strokeBorder(palette.hairline, lineWidth: 0.5))
                    }
                    .buttonStyle(.plain)
                    .padding(16)
                    .accessibilityLabel("Recentrer sur \(model.snapshot?.place.name ?? "le lieu")")
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { panel }
            .task {
                await player.load()
                // Tant que l'écran est visible, on vérifie l'arrivée d'une nouvelle image.
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 300_000_000_000)
                    guard !Task.isCancelled else { return }
                    if !player.isPlaying { await player.load() }
                }
            }
            .onDisappear { player.pause() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { Task { await player.load() } } else { player.pause() }
            }
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: 14) {
            switch player.phase {
            case .loading:
                Text("Chargement des images radar…").foregroundStyle(palette.soft)
                    .frame(maxWidth: .infinity, minHeight: 88, alignment: .leading)
            case .empty:
                message("Aucune image radar n’est publiée pour le moment.")
            case .failed(let error):
                message(error.errorDescription ?? "Radar indisponible.")
            case .ready:
                timeline
                RadarLegend()
            }
            HStack {
                Attribution(text: "Radar RainViewer", url: "https://www.rainviewer.com/")
                Spacer()
                if player.phase == .ready {
                    Text("Observations, sans prévision")
                        .font(.footnote).foregroundStyle(palette.soft)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .padding(.bottom, 8)
        .background(palette.background)
        .overlay(alignment: .top) { Hairline() }
    }

    private func message(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            Text(text).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button("Réessayer") { Task { await player.load(force: true) } }.fontWeight(.semibold)
        }
        .frame(minHeight: 88)
    }

    private var timeline: some View {
        HStack(spacing: 16) {
            Button { player.toggle() } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.title3)
                    .foregroundStyle(palette.background)
                    .frame(width: 52, height: 52)
                    .background(palette.ink, in: Circle())
            }
            .buttonStyle(.plain)
            .disabled(player.frames.count < 2)
            .accessibilityLabel(player.isPlaying ? "Pause" : "Lire l’animation")

            VStack(alignment: .leading, spacing: 2) {
                if let frame = player.frame {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(model.formatter.time(frame.date))
                            .font(.title2.weight(.light)).monospacedDigit()
                        Text(status(frame)).font(.footnote).foregroundStyle(palette.soft)
                    }
                }
                Slider(value: Binding(get: { Double(player.position) },
                                      set: { player.select(Int($0.rounded())) }),
                       in: 0...Double(max(player.frames.count - 1, 1)), step: 1)
                    .accessibilityLabel("Image radar")
                    .accessibilityValue(player.frame.map { model.formatter.time($0.date) } ?? "")
            }
        }
    }

    private func status(_ frame: RadarFrame) -> String {
        if player.isBuffering { return "Chargement…" }
        let age = AtmosFormatter.age(Date().timeIntervalSince(frame.date))
        return player.isStale ? "\(age), hors connexion" : age
    }
}

private struct RadarLegend: View {
    @Environment(\.palette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 14) {
                scale(RadarLegendStop.rain)
                scale(RadarLegendStop.snow).frame(width: 64)
            }
            HStack(spacing: 14) {
                HStack {
                    Text("Traces")
                    Spacer()
                    Text("Modérée")
                    Spacer()
                    Text("Violente")
                }
                Text("Neige").frame(width: 64, alignment: .leading)
            }
            .font(.caption)
            .foregroundStyle(palette.soft)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Légende : du beige et du bleu clair pour une pluie faible au rouge et au rose pour une pluie violente. Bleu pâle pour la neige.")
    }

    private func scale(_ stops: [RadarLegendStop]) -> some View {
        HStack(spacing: 1.5) {
            ForEach(stops) { Rectangle().fill(Color(hex: $0.hex)) }
        }
        .frame(height: 6)
        .clipShape(Capsule())
    }
}
