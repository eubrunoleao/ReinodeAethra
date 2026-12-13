// Flat ground mark on a PlaneMesh particle: cracks, scorch, magic circles, rings.
// Replaces Decal (not available in the Compatibility renderer): keep the plane a few cm above
// flat ground. Spin it with ParticleProcessMaterial "Rotate Y" + angular velocity, or spin_speed.
// Include from a file that sets render_mode (see vfx_ground_add.gdshader / vfx_ground_mix.gdshader).
#include "vfx_common.gdshaderinc"

group_uniforms Shape;
uniform sampler2D mask_tex : hint_default_white, filter_linear_mipmap, repeat_disable;
uniform float mask_scale = 1.0;
// extra rotation of the mask, radians per second
uniform float spin_speed = 0.0;
group_uniforms Reveal;
// grow from the center (radial) and/or draw itself around the circle (angular)
uniform float reveal_radial : hint_range(0.0, 1.0) = 0.0;
uniform float reveal_angular : hint_range(0.0, 1.0) = 0.0;
// fraction of the particle life the reveal takes
uniform float reveal_time : hint_range(0.01, 1.0) = 0.3;
group_uniforms Noise;
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float noise_scale = 1.0;
uniform vec2 noise_scroll = vec2(0.0);
uniform float noise_amount : hint_range(0.0, 1.0) = 0.0;
group_uniforms Erosion;
uniform float edge_softness : hint_range(0.001, 1.0) = 1.0;
uniform float erosion_bias : hint_range(-1.0, 1.0) = 0.0;
// fade for persistent meshes (VFXMesh drives it); multiplies the particle alpha
uniform float presence : hint_range(0.0, 1.0) = 1.0;
group_uniforms Color;
uniform sampler2D ramp_tex : source_color, hint_default_white, filter_linear, repeat_disable;
// 0 = by shape value, 1 = by age, 2 = by radius (center = right end of the ramp)
uniform int ramp_mode : hint_range(0, 2) = 0;
uniform vec4 tint : source_color = vec4(1.0);
uniform float emission : hint_range(0.0, 32.0) = 1.0;
uniform float alpha_scale : hint_range(0.0, 8.0) = 1.0;
group_uniforms;

varying vec2 v_custom;
varying float v_seed;

void vertex() {
	v_custom = INSTANCE_CUSTOM.xy;
	v_seed = fract(float(INSTANCE_ID) * 0.6180339);
}

void fragment() {
	vec2 p = (UV - 0.5) * mask_scale;
	p = vfx_rotate(p, TIME * spin_speed);
	float r = length(p) * 2.0;
	float m = texture(mask_tex, p + 0.5).r;
	float prog = clamp(v_custom.y / reveal_time, 0.0, 1.0);
	float ang = atan(p.y, p.x) / TAU + 0.5;
	m *= mix(1.0, 1.0 - smoothstep(prog * 1.05 - 0.06, prog * 1.05, r), reveal_radial);
	m *= mix(1.0, 1.0 - smoothstep(prog - 0.03, prog, ang), reveal_angular);
	float n = texture(noise_tex, UV * noise_scale + noise_scroll * TIME + v_seed * 3.3).r;
	float shape = m * mix(1.0, n, noise_amount);
	float thr = clamp(1.0 - COLOR.a * presence + erosion_bias, 0.0, 1.0);
	float a = vfx_erode(shape, thr, edge_softness);
	float heat = clamp((shape - thr) / max(1.0 - thr, 0.001), 0.0, 1.0);
	float rc = ramp_mode == 1 ? 1.0 - v_custom.y : (ramp_mode == 2 ? 1.0 - r : heat);
	ALBEDO = vfx_ramp(ramp_tex, rc) * tint.rgb * COLOR.rgb * emission;
	ALPHA = clamp(a * tint.a * alpha_scale, 0.0, 1.0);
}
