#include <RealityKit/RealityKit.h>
#include <metal_stdlib>
using namespace metal;

[[visible]]
void gridSurface(realitykit::surface_parameters params) {
    float2 uv = params.geometry().uv0();

    float line_width = 0.01;
    float spacing = 0.1;

    bool is_on_line = fmod(uv.x, spacing) < line_width || fmod(uv.y, spacing) < line_width;

    if (!is_on_line) {
        discard_fragment();
    }

    params.surface().set_base_color(half3(0.0));
    params.surface().set_emissive_color(half3(params.material_constants().base_color_tint().rgb));
}
