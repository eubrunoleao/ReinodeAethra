// Mesh particle: rings, slash arcs, cylinders, cones, domes. Everything is driven by UV:
// UV.x runs along the shape (around a ring, along an arc), UV.y across it (inner -> outer, bottom -> top).
// "sweep" reveals the mesh along UV.x over the particle life (a slash that draws itself).
// Include from a file that sets render_mode (see vfx_mesh_add.gdshader / vfx_mesh_mix.gdshader).
#include "vfx_common.gdshaderinc"

group_uniforms Shape;
uniform sampler2D mask_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec2 mask_tiling = vec2(1.0);
uniform vec2 mask_scroll = vec2(0.0);
// UV offset applied over the particle life (0 -> this value), e.g. a wave that travels once
uniform vec2 mask_age_scroll = vec2(0.0);
// soft visible range along UV.x / UV.y: rise from x to y, fall from z to w
uniform vec4 u_band = vec4(-1.0, 0.0, 1.0, 2.0);
uniform vec4 v_band = vec4(-1.0, 0.0, 1.0, 2.0);
group_uniforms Sweep;
uniform float sweep : hint_range(0.0, 1.0) = 0.0;
uniform float sweep_tail = 0.6;
uniform vec2 sweep_range = vec2(0.0, 1.6);
// > 1 = the head starts fast and slows down (snappy slashes)
uniform float sweep_ease = 2.0;
// 0 = the tail fades out softly; 1 = the tail is cut by the mask instead (hard streaks of
// different lengths: crisp anime slashes)
uniform float sweep_erode : hint_range(0.0, 1.0) = 0.0;
// > 0: the head is a sharp wedge this long (in UV.x) that grows from the outer edge (UV.y = 1)
uniform float sweep_point : hint_range(0.0, 1.0) = 0.0;
group_uniforms Sway;
// column bend set by a VFXSway parent: (reach m, full height m, waves per m, speed); x = 0 is off.
// Height is measured along the mesh's own Y axis from its origin, so keep swaying meshes unrotated.
uniform vec4 sway = vec4(0.0);
uniform float sway_time = 0.0;
group_uniforms Noise;
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec2 noise_tiling = vec2(1.0);
uniform vec2 noise_scroll = vec2(0.0);
uniform float noise_amount : hint_range(0.0, 1.0) = 0.0;
uniform float distort_amount : hint_range(0.0, 0.5) = 0.0;
group_uniforms Erosion;
uniform float edge_softness : hint_range(0.001, 1.0) = 1.0;
uniform float erosion_bias : hint_range(-1.0, 1.0) = 0.0;
// fade for persistent meshes (VFXMesh drives it); multiplies the particle alpha
uniform float presence : hint_range(0.0, 1.0) = 1.0;
group_uniforms Color;
uniform sampler2D ramp_tex : source_color, hint_default_white, filter_linear, repeat_disable;
// 0 = by shape value, 1 = by age, 2 = by UV.y, 3 = by distance behind the sweep head
uniform int ramp_mode : hint_range(0, 3) = 0;
uniform vec4 tint : source_color = vec4(1.0);
uniform float emission : hint_range(0.0, 32.0) = 1.0;
uniform float alpha_scale : hint_range(0.0, 8.0) = 1.0;
// > 0 fades faces seen edge-on (soft cylinders and domes), < 0 brightens them (rim)
uniform float fresnel = 0.0;
group_uniforms;

varying vec2 v_custom;
varying float v_seed;

void vertex() {
	v_custom = INSTANCE_CUSTOM.xy;
	v_seed = fract(float(INSTANCE_ID) * 0.6180339);
	if (sway.x > 0.0) {
		vec3 sc = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
		VERTEX.xz += vfx_sway(VERTEX.y * sc.y, sway, sway_time) / max(sc.xz, vec2(1e-4));
	}
}

void fragment() {
	float age = v_custom.y;
	vec2 nuv = UV * noise_tiling + noise_scroll * TIME + v_seed * 5.31;
	float n = texture(noise_tex, nuv).r;
	vec2 muv = UV * mask_tiling + mask_scroll * TIME + mask_age_scroll * age + (n - 0.5) * distort_amount;
	float shape = texture(mask_tex, muv).r * vfx_band(UV.x, u_band) * vfx_band(UV.y, v_band);
	float behind = 0.0;
	float cut = 0.0;
	if (sweep > 0.0) {
		float head = mix(sweep_range.x, sweep_range.y, 1.0 - pow(1.0 - clamp(age, 0.0, 1.0), sweep_ease));
		behind = head - UV.x;
		float lead = smoothstep(-0.025, 0.0, behind);
		float tail = clamp(1.0 - behind / max(sweep_tail, 0.001), 0.0, 1.0);
		shape *= mix(1.0, lead * mix(tail * tail, step(0.0001, tail), sweep_erode), sweep);
		cut = (1.0 - tail) * sweep_erode * sweep;
		if (sweep_point > 0.0) {
			shape *= step(1.0 - clamp(behind / sweep_point, 0.0, 1.0), UV.y + 0.0001);
		}
	}
	shape *= mix(1.0, n, noise_amount);
	if (fresnel != 0.0) {
		float f = abs(dot(normalize(NORMAL), VIEW));
		shape *= fresnel > 0.0 ? pow(f, fresnel) : 1.0 + pow(1.0 - f, -fresnel) * 2.0;
	}
	float thr = clamp(1.0 - COLOR.a * presence + erosion_bias + cut, 0.0, 1.0);
	// shape can pass 1 (rim boost): clamp it, or the rim would outlive a fully faded layer
	float a = vfx_erode(min(shape, 1.0), thr, edge_softness);
	float heat = clamp((shape - thr) / max(1.0 - thr, 0.001), 0.0, 1.0);
	float rc = heat;
	if (ramp_mode == 1) {
		rc = 1.0 - age;
	} else if (ramp_mode == 2) {
		rc = UV.y;
	} else if (ramp_mode == 3) {
		rc = 1.0 - clamp(behind / max(sweep_tail, 0.001), 0.0, 1.0);
	}
	vec3 col = vfx_ramp(ramp_tex, rc);
	ALBEDO = col * tint.rgb * COLOR.rgb * emission;
	ALPHA = clamp(a * tint.a * alpha_scale, 0.0, 1.0);
}
