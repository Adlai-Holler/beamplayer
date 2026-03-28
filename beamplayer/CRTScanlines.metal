#include <metal_stdlib>
using namespace metal;

kernel void crtBasic(
    texture2d<half, access::read>  inTexture  [[texture(0)]],
    texture2d<half, access::write> outTexture [[texture(1)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= inTexture.get_width() || gid.y >= inTexture.get_height()) {
        return;
    }

    half4 color = inTexture.read(gid);

    // Basic horizontal scanlines at 50% opacity
    // Every 4 pixels a 1-pixel dark line (feels very CRT-ish)
    const int spacing = 4;
    const int thickness = 1;

    if ((gid.y % spacing) < thickness) {
        color.rgb *= 0.5h;   // 50% opacity black overlay = multiply by 0.5
    }

    outTexture.write(color, gid);
}

struct CRTParams {
    float scanlineIntensity;   // 0.0 – 1.0 (default 0.7)
    float maskIntensity;       // 0.0 – 1.0 (default 0.6)
    float curvature;           // 0.0 – 0.3 (default 0.15)
    float vignette;            // 0.0 – 1.0 (default 0.3)
};
kernel void crtNice(
    texture2d<half, access::read>  inTexture  [[texture(0)]],
    texture2d<half, access::write> outTexture [[texture(1)]],
    constant CRTParams &params    [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= inTexture.get_width() || gid.y >= inTexture.get_height()) {
        return;
    }

    float2 size = float2(inTexture.get_width(), inTexture.get_height());
    float2 uv = float2(gid) / size;

    // === Gentle curvature with proper mapping ===
    float2 curved = uv * 2.0 - 1.0;
    float radius = length(curved);

    // Mild distortion
    float distortion = 1.0 + params.curvature * radius * radius;
    float2 curvedUV = (curved / distortion + 1.0) * 0.5;   // ← INVERTED division for barrel

    // Clamp to prevent black borders
    curvedUV = clamp(curvedUV, float2(0.0), float2(1.0));

    // Sample the original texture with curved coordinates
    half4 color = inTexture.read(uint2(curvedUV * size));

    // === Scanlines (resolution-aware, gentler) ===
    float scan = sin(uv.y * size.y * 3.14159 * 1.6) * 0.5 + 0.5;
    color.rgb *= 1.0 - params.scanlineIntensity * (1.0 - scan) * 0.7;

    // === Soft RGB mask ===
    float maskPhase = uv.x * size.x * 3.0;
    float maskFrac = fract(maskPhase);
    half3 mask = half3(1.0);

    if (maskFrac < 0.333)      mask = half3(1.0, 0.68, 0.68);
    else if (maskFrac < 0.666) mask = half3(0.68, 1.0, 0.68);
    else                       mask = half3(0.68, 0.68, 1.0);

    color.rgb *= mix(half3(1.0), mask, params.maskIntensity * 0.35);

    // Light bloom
    half brightness = dot(color.rgb, half3(0.299, 0.587, 0.114));
    if (brightness > 1.35) {
        color.rgb += (color.rgb - half3(1.0)) * 0.08;
    }

    // Vignette
    float vignette = 1.0 - params.vignette * radius * radius * 0.7;
    color.rgb *= vignette;

    outTexture.write(color, gid);
}
