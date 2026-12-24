import SwiftUI

/// Navigation : une règle graduée dont l'aiguille cuivre glisse vers la rubrique choisie.
struct ObservatoryNavigation: View {
    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var selection: AppTab
    @State private var centers: [AppTab: CGFloat] = [:]

    var body: some View {
        VStack(spacing: 0) {
            ruler
            HStack(spacing: 0) {
                ForEach(AppTab.allCases, id: \.self) { tab in
                    Button { selection = tab } label: {
                        Text(tab.title)
                            .font(.reading(.callout, weight: selection == tab ? .semibold : .regular))
                            .foregroundStyle(selection == tab ? palette.ink : palette.soft)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .frame(minHeight: 46)
                            .padding(.horizontal, 6)
                            .contentShape(Rectangle())
                            .background {
                                GeometryReader { proxy in
                                    Color.clear.preference(key: TabCenterKey.self,
                                                           value: [tab: proxy.frame(in: .named("navigation")).midX])
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selection == tab ? [.isSelected] : [])
                    if tab != AppTab.allCases.last { Spacer(minLength: 0) }
                }
            }
            .padding(.horizontal, 18)
        }
        .coordinateSpace(name: "navigation")
        .onPreferenceChange(TabCenterKey.self) { centers = $0 }
        .background(palette.field.ignoresSafeArea(edges: .bottom))
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Rubriques")
    }

    private var ruler: some View {
        ZStack(alignment: .topLeading) {
            Canvas { context, size in
                var ticks = Path()
                for (i, x) in stride(from: 0.0, through: size.width, by: 6).enumerated() {
                    ticks.move(to: CGPoint(x: x, y: 0))
                    ticks.addLine(to: CGPoint(x: x, y: i % 5 == 0 ? 6 : 3))
                }
                context.stroke(ticks, with: .color(palette.rule), lineWidth: 0.75)
            }
            if let x = centers[selection] {
                Rectangle().fill(palette.mark)
                    .frame(width: 2, height: 11)
                    .offset(x: x - 1)
                    .animation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.78), value: x)
            }
        }
        .frame(height: 11)
        .accessibilityHidden(true)
    }
}

private struct TabCenterKey: PreferenceKey {
    static let defaultValue: [AppTab: CGFloat] = [:]
    static func reduce(value: inout [AppTab: CGFloat], nextValue: () -> [AppTab: CGFloat]) {
        value.merge(nextValue()) { $1 }
    }
}
