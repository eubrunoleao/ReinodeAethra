shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Camera-facing flare: white-hot core, soft halo, and thin streaks (anamorphic cross, optional
// diagonals). Works on a particle (alpha = particle alpha) or a VFXMesh quad (presence).
#include "vfx_common.gdshaderinc"

group_uniforms Shape;
uniform float core_size : hint_range(0.01, 0.6) = 0.08;
uniform float halo_size : hint_range(0.02, 1.0) = 0.3;
uniform float halo_gain : hint_range(0.0, 2.0) = 0.5;
// streak length along each arm (1 = reaches the quad edge) and thickness
uniform vec2 streak_h = vec2(1.0, 0.025);
uniform vec2 streak_v = vec2(0.45, 0.02);
uniform float streak_gain : hint_range(0.0, 8.0) = 3.0;
uniform vec2 streak_diag = vec2(0.5, 0.018);
uniform float diag_gain : hint_range(0.0, 4.0) = 0.0;
// roll of the whole flare in radians (a particle's own rotation adds to it)
uniform float roll = 0.0;
group_uniforms Color;
uniform sampler2D ramp_tex : source_color, hint_default_white, filter_linear, repeat_disable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float emission : hint_range(0.0, 32.0) = 2.0;
uniform float alpha_scale : hint_range(0.0, 8.0) = 1.0;
uniform float presence : hint_range(0.0, 1.0) = 1.0;
group_uniforms;

varying vec2 v_custom;

float vfx_streak(vec2 p, vec2 shape) {
	float len = pow(clamp(1.0 - abs(p.x) / max(shape.x * 0.5, 0.001), 0.0, 1.0), 1.25);
	float th = 1.0 / (1.0 + pow(abs(p.y) / max(shape.y * 2.2, 0.001), 1.3));
	return len * th;
}

void vertex() {
	v_custom = INSTANCE_CUSTOM.xy;
	MODELVIEW_MATRIX = VIEW_MATRIX * vfx_billboard(MODEL_MATRIX, INV_VIEW_MATRIX, 1);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	VERTEX.xy = vfx_rotate(VERTEX.xy, v_custom.x + roll);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float core = exp(-pow(r / core_size, 2.0));
	float halo = pow(clamp(1.0 - r / (halo_size * 1.4), 0.0, 1.0), 1.6) * halo_gain * 1.3;
	float st = vfx_streak(p, streak_h) + vfx_streak(p.yx, streak_v);
	vec2 d1 = vec2(p.x + p.y, p.x - p.y) * 0.7071;
	float dg = vfx_streak(d1, streak_diag) + vfx_streak(d1.yx, streak_diag);
	float edge = 1.0 - smoothstep(0.9, 1.0, max(abs(p.x), abs(p.y)));
	float v = (core + halo + st * streak_gain * 0.6 + dg * diag_gain) * edge;
	float a = clamp(COLOR.a * presence, 0.0, 1.0);
	float heat = clamp(v * 0.7, 0.0, 1.0);
	ALBEDO = vfx_ramp(ramp_tex, heat) * tint.rgb * COLOR.rgb * emission * (0.5 + v * 0.7);
	ALPHA = clamp(v * a * tint.a * alpha_scale, 0.0, 1.0);
}
