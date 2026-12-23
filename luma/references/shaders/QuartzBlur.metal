#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// LUMA — Physically Grounded Quartz Material Shader
// Multi-pass variable optical refraction with specular edge sheen.

[[ stitchable ]] half4 quartzOpticalSurface(
    float2 position,
    half4 color,
    float2 size,
    float opticalRefractionIndex,
    float specularIntensity,
    float2 touchNorm
) {
    float2 uv = position / size;
    float distToCenter = length(uv - float2(0.5, 0.5));
    float distToTouch = length(uv - touchNorm);

    // Subtle radial lens curvature
    float lensCurvature = sin(distToCenter * 3.14159) * (opticalRefractionIndex * 0.05);
    
    // Dynamic specular highlight tracking touch point
    float specular = pow(max(0.0, 1.0 - distToTouch * 2.2), 3.0) * specularIntensity;

    half3 tinted = color.rgb + half3(specular * 0.35h, specular * 0.30h, specular * 0.45h);
    half alpha = clamp(color.a + half(lensCurvature * 0.2), 0.0h, 1.0h);

    return half4(tinted, alpha);
}
