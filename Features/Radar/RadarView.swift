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
            .overlay(alignment: .top) { header }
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

    /// L'heure de l'image est l'information principale : elle prend la place du titre.
    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                if player.phase == .ready, let frame = player.frame {
                    Text(model.formatter.time(frame.date))
                        .font(.system(size: 54, design: .serif))
                        .monospacedDigit()
                        .tracking(-1.5)
                    Annotation(status(frame))
                } else {
                    Text("Radar").font(.system(size: 46, design: .serif))
                }
            }
            .accessibilityElement(children: .combine)
            Spacer()
            if let place = model.snapshot?.place {
                Button { recenter += 1 } label: {
                    VStack(alignment: .trailing, spacing: 5) {
                        StationMark()
                        Text(place.name).font(.reading(.footnote)).lineLimit(1)
                    }
                    .frame(minWidth: 56, minHeight: 48, alignment: .topTrailing)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.top, 14)
                .accessibilityLabel("Recentrer sur \(place.name)")
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 6)
        .padding(.bottom, 46)
        .background {
            // Dégagement pour lire l'heure sur la carte.
            LinearGradient(colors: [palette.field.opacity(0.94), palette.field.opacity(0.72), palette.field.opacity(0)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        }
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch player.phase {
            case .loading:
                Text("Réception des images radar…").font(.reading(.body)).foregroundStyle(palette.soft)
                    .frame(maxWidth: .infinity, minHeight: 92, alignment: .leading)
            case .empty:
                message("Aucune image radar n’est publiée pour le moment.")
            case .failed(let error):
                message(error.errorDescription ?? "Radar indisponible.")
            case .ready:
                HStack(alignment: .center, spacing: 16) {
                    Button { player.toggle() } label: {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.title2)
                            .frame(width: 44, height: 56, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(player.frames.count < 2)
                    .accessibilityLabel(player.isPlaying ? "Pause" : "Lire l’animation")
                    FrameRuler(frames: player.frames, position: player.position, formatter: model.formatter) { player.select($0) }
                }
                RadarLegend()
            }
            HStack {
                Attribution(text: "Radar RainViewer", url: "https://www.rainviewer.com/")
                Spacer()
                if player.phase == .ready { Annotation("Observé, non prévu") }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 24)
        .padding(.top, 10)
        .background(palette.field)
    }

    private func message(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(text).font(.reading(.body)).fixedSize(horizontal: false, vertical: true)
            Button("Réessayer") { Task { await player.load(force: true) } }.buttonStyle(ReferenceButtonStyle())
        }
        .frame(maxWidth: .infinity, minHeight: 92, alignment: .leading)
    }

    private func status(_ frame: RadarFrame) -> String {
        if player.isBuffering { return "Réception…" }
        let age = AtmosFormatter.age(Date().timeIntervalSince(frame.date))
        return player.isStale ? "\(age), hors connexion" : age
    }
}

/// Échelle de temps : une graduation par image reçue, une aiguille cuivre que l'on déplace du doigt.
private struct FrameRuler: View {
    @Environment(\.palette) private var palette
    let frames: [RadarFrame]
    let position: Int
    let formatter: AtmosFormatter
    let select: (Int) -> Void

    var body: some View {
        GeometryReader { proxy in
            let step = proxy.size.width / CGFloat(max(frames.count - 1, 1))
            Canvas { context, size in
                let base = size.height - 20
                var ticks = Path()
                ticks.move(to: CGPoint(x: 0, y: base)); ticks.addLine(to: CGPoint(x: size.width, y: base))
                for (i, frame) in frames.enumerated() {
                    let isHour = Int(frame.time) % 3600 == 0, isHalf = Int(frame.time) % 1800 == 0
                    let x = CGFloat(i) * step
                    ticks.move(to: CGPoint(x: x, y: base)); ticks.addLine(to: CGPoint(x: x, y: base - (isHour ? 15 : (isHalf ? 11 : 7))))
                    if isHour, x > 14, x < size.width - 14 {
                        context.draw(Text(formatter.time(frame.date)).font(.system(size: 11, weight: .medium)).monospacedDigit()
                            .foregroundStyle(palette.soft), at: CGPoint(x: x, y: base + 11))
                    }
                }
                context.stroke(ticks, with: .color(palette.soft.opacity(0.75)), lineWidth: 0.9)
                let x = CGFloat(position) * step
                context.fill(Path(CGRect(x: min(max(x - 1, 0), size.width - 2), y: base - 27, width: 2, height: 31)), with: .color(palette.mark))
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                select(Int((value.location.x / step).rounded()))
            })
        }
        .frame(height: 56)
        .accessibilityElement()
        .accessibilityLabel("Image radar")
        .accessibilityValue(frames.indices.contains(position) ? formatter.time(frames[position].date) : "")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: select(position + 1)
            case .decrement: select(position - 1)
            @unknown default: break
            }
        }
    }
}

/// Échelle officielle des réflectivités, cotée en dBZ.
private struct RadarLegend: View {
    @Environment(\.palette) private var palette

    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            scale(RadarLegendStop.rain, start: "Faible", end: "Violente")
            scale(RadarLegendStop.snow, start: "Neige", end: "").frame(width: 72)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Légende : du beige et du bleu clair pour une pluie faible au rouge et au rose pour une pluie violente. Bleu pâle pour la neige.")
    }

    private func scale(_ stops: [RadarLegendStop], start: String, end: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 0) {
                ForEach(stops) { Rectangle().fill(Color(hex: $0.hex)) }
            }
            .frame(height: 5)
            HStack {
                Text(start)
                Spacer(minLength: 0)
                Text(end)
            }
            .font(.reading(.caption))
            .foregroundStyle(palette.soft)
            .lineLimit(1)
        }
    }
}
