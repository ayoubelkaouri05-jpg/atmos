#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

/// Fait dériver les nuages d'une image fixe.
///
/// Deux copies décalées dans le temps se relaient en fondu : le mouvement ne s'arrête jamais et ne se répète pas
/// visiblement. Les nuages au zénith avancent plus vite que ceux de l'horizon, d'où la profondeur.
[[ stitchable ]] half4 atmosFlow(float2 position, SwiftUI::Layer layer, float2 size, float time, float2 wind) {
    const float horizon = size.y * 0.79;
    if (position.y > horizon) {
        // La mer : une ondulation qui s'élargit en approchant.
        float depth = (position.y - horizon) / max(size.y - horizon, 1.0);
        float sway = sin(position.y * (0.55 - 0.35 * depth) + time * 0.9) + 0.6 * sin(position.y * 0.21 - time * 0.55 + position.x * 0.012);
        return layer.sample(position + float2(sway * (0.4 + 2.6 * depth), 0));
    }
    float height = 1.0 - position.y / horizon;
    float2 velocity = wind * (0.18 + 0.82 * height * height + 0.35 * height);
    const float period = 26.0;
    float a = fract(time / period), b = fract(time / period + 0.5);
    float blend = abs(2.0 * a - 1.0);
    half4 first = layer.sample(position - velocity * (a - 0.5));
    half4 second = layer.sample(position - velocity * (b - 0.5));
    return mix(first, second, half(smoothstep(0.0, 1.0, blend)));
}
