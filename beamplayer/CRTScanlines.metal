#include <metal_stdlib>
using namespace metal;

kernel void crtScanlines(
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
