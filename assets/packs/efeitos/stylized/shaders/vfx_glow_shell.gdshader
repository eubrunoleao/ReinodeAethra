shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Glow shell for spheres, domes and cylinders: bright rim where the surface turns edge-on, a
// hex cell grid drawn as thin lines, cells that flicker one by one, and a scan band that runs up.
// Everything is procedural (no textures except the color ramp).
#include "vfx_common.gdshaderinc"

group_uniforms Rim;
uniform float rim_power : hint_range(0.5, 8.0) = 2.5;
uniform float rim_strength : hint_range(0.0, 4.0) = 1.2;
// faint fill seen through the shell, brightest at the rim
// fades the very edge of the silhouette so a cylinder column reads as a soft beam, not a box
uniform float edge_fade : hint_range(0.0, 1.0) = 0.0;
uniform float fill : hint_range(0.0, 1.0) = 0.06;
group_uniforms Cells;
// cells around the full turn (UV.x); the grid is squashed to stay roughly regular on a sphere
uniform float cells = 12.0;
uniform float cell_rows_ratio = 0.5;
uniform float line_width : hint_range(0.005, 0.3) = 0.06;
uniform float line_strength : hint_range(0.0, 4.0) = 1.0;
// 0 = every cell the same, 1 = cells light up one by one at random
uniform float cell_flicker : hint_range(0.0, 1.0) = 0.6;
uniform float flicker_speed = 1.4;
// filled cells glow softly inside the lines
uniform float cell_fill : hint_range(0.0, 1.0) = 0.25;
group_uniforms Scan;
uniform float scan_speed = 0.35;
uniform float scan_width : hint_range(0.01, 0.5) = 0.08;
uniform float scan_strength : hint_range(0.0, 4.0) = 0.8;
// soft fade at the bottom / top edge of a column or dome (fraction of UV.y); 0 = hard edge
uniform vec2 v_fade = vec2(0.0);
// fade by mesh height (a base-at-origin cylinder, 0..1) instead of UV.y: x fades the bottom, y the top
uniform bool height_fade = false;
group_uniforms Color;
uniform sampler2D ramp_tex : source_color, hint_default_white, filter_linear, repeat_disable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float emission : hint_range(0.0, 32.0) = 1.5;
uniform float alpha_scale : hint_range(0.0, 8.0) = 1.0;
// fade for persistent meshes (VFXMesh drives it)
uniform float presence : hint_range(0.0, 1.0) = 1.0;
group_uniforms;

varying float v_seed;
varying float v_h;

// distance from the cell center to its edge, ~0 at the line; returns (edge distance, cell id)
vec3 vfx_hex(vec2 p) {
	vec2 s = vec2(1.0, 1.7320508);
	vec4 hc = floor(vec4(p, p - vec2(0.5, 1.0)) / s.xyxy) + 0.5;
	vec4 h = vec4(p - hc.xy * s, p - (hc.zw + 0.5) * s);
	bool first = dot(h.xy, h.xy) < dot(h.zw, h.zw);
	vec2 q = first ? h.xy : h.zw;
	vec2 id = first ? hc.xy : hc.zw + 0.5;
	vec2 a = abs(q);
	float d = max(dot(a, normalize(vec2(1.0, 1.7320508))), a.x);
	return vec3(0.5 - d, id);
}

void vertex() {
	v_h = VERTEX.y;
	v_seed = fract(float(INSTANCE_ID) * 0.6180339);
}

void fragment() {
	float f = 1.0 - abs(dot(normalize(NORMAL), VIEW));
	float rim = pow(clamp(f, 0.0, 1.0), rim_power);
	vec2 gp = vec2(UV.x * cells, UV.y * cells * cell_rows_ratio);
	vec3 hx = vfx_hex(gp);
	float line = (1.0 - smoothstep(0.0, line_width * 2.6, hx.x)) * 0.7;
	float rnd = vfx_hash13(vec3(hx.yz, 3.7));
	float tw = 0.5 + 0.5 * sin(TIME * flicker_speed * (0.6 + rnd) + rnd * 40.0);
	float lit = mix(1.0, smoothstep(0.55, 1.0, tw), cell_flicker);
	float scan = 1.0 - smoothstep(0.0, scan_width, abs(fract(UV.y - TIME * scan_speed) - 0.5));
	scan = pow(scan, 3.0);
	float v = fill * (0.4 + rim)
			+ rim * rim_strength
			+ line * line_strength * (0.25 + 0.75 * lit) * (0.35 + rim)
			+ cell_fill * lit * smoothstep(0.0, 0.25, hx.x) * (0.3 + rim)
			+ scan * scan_strength * (0.2 + rim);
	float hh = height_fade ? clamp(v_h, 0.0, 1.0) : UV.y;
	v *= smoothstep(0.0, max(v_fade.x, 0.001), hh) * (1.0 - smoothstep(1.0 - max(v_fade.y, 0.001), 1.0, hh));
	v *= 1.0 - edge_fade * smoothstep(0.55, 0.98, f);
	float heat = clamp(v * 0.55, 0.0, 1.0);
	ALBEDO = vfx_ramp(ramp_tex, heat) * tint.rgb * emission * (0.6 + v * 0.5);
	ALPHA = clamp(v * tint.a * alpha_scale * presence, 0.0, 1.0);
}
