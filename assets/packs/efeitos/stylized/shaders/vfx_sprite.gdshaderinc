// Camera-facing particle sprite: shaped by a grayscale mask, broken up by noise, eaten away by
// alpha erosion (threshold = 1 - particle alpha) and colored through a ramp (toon bands).
// Include from a file that sets render_mode (see vfx_sprite_add.gdshader / vfx_sprite_mix.gdshader).
#include "vfx_common.gdshaderinc"

group_uniforms Shape;
// 0 = use the particle transform as is, 1 = face the camera, 2 = face the camera around the
// particle's Y axis (set GPUParticles3D.transform_align = Y To Velocity for stretched sparks).
uniform int billboard : hint_range(0, 2) = 1;
uniform bool use_particle_rotation = true;
uniform sampler2D mask_tex : hint_default_white, filter_linear_mipmap, repeat_disable;
uniform vec2 mask_scale = vec2(1.0);
group_uniforms Noise;
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float noise_scale = 1.0;
uniform vec2 noise_scroll = vec2(0.0);
uniform float noise_amount : hint_range(0.0, 1.0) = 0.0;
uniform float distort_amount : hint_range(0.0, 0.5) = 0.0;
group_uniforms Erosion;
// 1.0 = soft fade, small = crisp edge that eats the shape as the particle alpha drops
uniform float edge_softness : hint_range(0.001, 1.0) = 1.0;
uniform float erosion_bias : hint_range(-1.0, 1.0) = 0.0;
// fade for persistent meshes (VFXMesh drives it); multiplies the particle alpha
uniform float presence : hint_range(0.0, 1.0) = 1.0;
group_uniforms Color;
uniform sampler2D ramp_tex : source_color, hint_default_white, filter_linear, repeat_disable;
// 0 = ramp by shape value (core -> edge), 1 = ramp by age (young = right end of the ramp)
uniform float ramp_by_age : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint : source_color = vec4(1.0);
uniform float emission : hint_range(0.0, 32.0) = 1.0;
uniform float alpha_scale : hint_range(0.0, 8.0) = 1.0;
group_uniforms;

varying vec2 v_custom;
varying float v_seed;

void vertex() {
	v_custom = INSTANCE_CUSTOM.xy;
	v_seed = fract(float(INSTANCE_ID) * 0.6180339);
	if (billboard > 0) {
		MODELVIEW_MATRIX = VIEW_MATRIX * vfx_billboard(MODEL_MATRIX, INV_VIEW_MATRIX, billboard);
		MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	}
	if (use_particle_rotation && billboard == 1) {
		VERTEX.xy = vfx_rotate(VERTEX.xy, v_custom.x);
	}
}

void fragment() {
	vec2 nuv = UV * noise_scale + noise_scroll * TIME + vec2(v_seed * 7.13, v_seed * 3.71);
	float n = texture(noise_tex, nuv).r;
	vec2 uv = (UV - 0.5) * mask_scale + 0.5 + (n - 0.5) * distort_amount;
	float m = texture(mask_tex, uv).r;
	float shape = m * mix(1.0, n, noise_amount);
	float thr = clamp(1.0 - COLOR.a * presence + erosion_bias, 0.0, 1.0);
	float a = vfx_erode(shape, thr, edge_softness);
	float heat = clamp((shape - thr) / max(1.0 - thr, 0.001), 0.0, 1.0);
	vec3 col = vfx_ramp(ramp_tex, mix(heat, 1.0 - v_custom.y, ramp_by_age));
	ALBEDO = col * tint.rgb * COLOR.rgb * emission;
	ALPHA = clamp(a * tint.a * alpha_scale, 0.0, 1.0);
}
