#if DEBUG
import SwiftUI
import WidgetKit

private func sample(_ code: Int, day: Bool = true, temperature: Double = 7, rainFrom: Int? = 3,
                    theme: WidgetThemePreference = .dark) -> AtmosEntry {
    var settings = AtmosSettings()
    settings.widgets.theme = theme
    return AtmosEntry(date: PreviewData.date,
                      snapshot: PreviewData.snapshot(code: code, isDay: day, temperature: temperature, rainFrom: rainFrom),
                      settings: settings, chart: PreviewData.chart, chartDate: PreviewData.date)
}

#Preview("Petit", as: .systemSmall) { AtmosHomeWidget() } timeline: {
    sample(3)
    sample(0, day: false, temperature: -2, rainFrom: nil)
    sample(95, theme: .light)
    AtmosEntry(date: .now, snapshot: nil, settings: AtmosSettings())
}

#Preview("Moyen", as: .systemMedium) { AtmosHomeWidget() } timeline: {
    sample(2)
    sample(61, rainFrom: 0)
    sample(71, temperature: -1, theme: .light)
}

#Preview("Grand", as: .systemLarge) { AtmosHomeWidget() } timeline: {
    sample(3)
    sample(95)
    sample(2, theme: .light)
}

#Preview("Verrouillé, ligne", as: .accessoryInline) { AtmosLockWidget() } timeline: { sample(3) }
#Preview("Verrouillé, rond", as: .accessoryCircular) { AtmosLockWidget() } timeline: { sample(3) }
#Preview("Verrouillé, rectangle", as: .accessoryRectangular) { AtmosLockWidget() } timeline: { sample(3) }
#endif
