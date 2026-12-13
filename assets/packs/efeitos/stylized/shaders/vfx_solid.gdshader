shader_type spatial;
// Opaque toon solid for mesh particles: cartoon smoke / dust / fire puffs (lumpy spheres),
// rock debris and ice crystals (faceted). Two-tone lighting from a fixed direction (by default
// relative to the camera, so the puffs keep their volume from every angle and in every renderer),
// a hot core, rim light, a soft dark outline that separates overlapping puffs, and a crisp
// erosion that eats the mesh as the particle alpha drops. Opaque, so puffs never need sorting.
render_mode unshaded, cull_back, depth_draw_opaque, shadows_disabled;

#include "vfx_common.gdshaderinc"

group_uniforms Shape;
// vertex noise displacement along the normal (0 for rocks and crystals)
uniform float displace : hint_range(0.0, 1.0) = 0.0;
uniform float displace_freq = 1.8;
uniform float boil_speed = 0.8;
// flat shading from screen derivatives: low-poly look for rocks and crystals
uniform bool faceted = false;
group_uniforms Light;
// on: light_dir is in view space (x right, y up, z toward the camera); off: world space
uniform bool light_from_view = true;
uniform vec3 light_dir = vec3(-0.55, 0.7, 0.45);
uniform vec4 lit_color : source_color = vec4(1.0);
uniform vec4 shade_color : source_color = vec4(0.55, 0.5, 0.65, 1.0);
uniform float shade_threshold : hint_range(-1.0, 1.0) = 0.05;
uniform float shade_softness : hint_range(0.0, 0.5) = 0.04;
// wobbles the light/shade border with noise, so a puff reads as a lumpy cloud, not a ball
uniform float shade_noise : hint_range(0.0, 1.5) = 0.0;
uniform float shade_noise_freq = 3.2;
// third, darker tone deep in the shade (a = amount)
uniform vec4 deep_color : source_color = vec4(0.0, 0.0, 0.0, 0.0);
uniform float deep_threshold : hint_range(-1.0, 1.0) = -0.45;
// small bright cap where the light hits straight on (a = amount)
uniform vec4 highlight_color : source_color = vec4(1.0, 1.0, 1.0, 0.0);
uniform float highlight_threshold : hint_range(-1.0, 1.0) = 0.72;
uniform vec4 rim_color : source_color = vec4(1.0);
uniform float rim_amount : hint_range(0.0, 4.0) = 0.0;
uniform float rim_power : hint_range(0.5, 8.0) = 3.0;
// color toward the middle of the silhouette (a = amount): hot cores in fire balls
uniform vec4 core_color : source_color = vec4(1.0, 1.0, 1.0, 0.0);
uniform float core_power : hint_range(0.5, 8.0) = 2.5;
// darkening at the silhouette (a = amount); separates puffs that overlap
uniform vec4 outline_color : source_color = vec4(0.0, 0.0, 0.0, 0.0);
uniform float outline_width : hint_range(0.0, 0.6) = 0.22;
// random brightness per particle (0.2 = +-10 %)
uniform float variation : hint_range(0.0, 1.0) = 0.0;
group_uniforms Color;
// multiplies the color over the particle life (fire: white -> orange -> dark smoke)
uniform sampler2D ramp_tex : source_color, hint_default_white, filter_linear, repeat_disable;
uniform float ramp_by_age : hint_range(0.0, 1.0) = 0.0;
// HDR multiplier (> 1 glows)
uniform float emission : hint_range(0.0, 32.0) = 1.0;
// emission fades with age: 1 = full emission at birth, none at death
uniform float emission_falloff : hint_range(0.0, 1.0) = 0.0;
group_uniforms Erosion;
uniform float erosion_scale = 2.4;
uniform float erosion_bias : hint_range(-1.0, 1.0) = 0.0;
// > 0: the silhouette erodes first, so puffs shrink into a ragged core instead of getting holes
uniform float erosion_facing : hint_range(0.0, 1.0) = 0.0;
uniform vec4 edge_color : source_color = vec4(0.0, 0.0, 0.0, 0.0);
uniform float edge_width : hint_range(0.0, 0.3) = 0.06;
group_uniforms;

varying vec3 v_obj;
varying vec2 v_custom;
varying float v_seed;

void vertex() {
	v_custom = INSTANCE_CUSTOM.xy;
	v_seed = fract(float(INSTANCE_ID) * 0.6180339);
	v_obj = VERTEX;
	if (displace > 0.0) {
		// a broad lean that changes the whole outline, plus finer boiling bumps
		vec3 q = vec3(v_seed * 13.1, TIME * boil_speed, v_seed * 7.7);
		float n = vfx_noise3(VERTEX * displace_freq * 0.45 + q * 0.6) * 0.6 + vfx_fbm3(VERTEX * displace_freq + q) * 0.4;
		VERTEX += NORMAL * (n - 0.5) * 2.2 * displace;
	}
}

void fragment() {
	vec3 nv = normalize(NORMAL);
	if (faceted) {
		// flat face normal; screen-space derivatives flip sign between Vulkan and OpenGL,
		// so turn it toward the camera (only front faces are drawn)
		vec3 fn = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
		nv = dot(fn, VIEW) < 0.0 ? -fn : fn;
	}
	vec3 nw = normalize((INV_VIEW_MATRIX * vec4(nv, 0.0)).xyz);
	float l = dot(light_from_view ? nv : nw, normalize(light_dir));
	if (shade_noise > 0.0) {
		l += (vfx_fbm3(v_obj * shade_noise_freq + vec3(v_seed * 9.1, TIME * boil_speed * 0.35, 0.0)) - 0.5) * shade_noise;
	}
	float soft = max(shade_softness, 0.0001);
	float lit = smoothstep(shade_threshold - soft, shade_threshold + soft, l);
	vec3 base = mix(shade_color.rgb, lit_color.rgb, lit);
	base = mix(base, deep_color.rgb, (1.0 - smoothstep(deep_threshold - soft, deep_threshold + soft, l)) * deep_color.a);
	base = mix(base, highlight_color.rgb, smoothstep(highlight_threshold - soft, highlight_threshold + soft, l) * highlight_color.a);
	float facing = clamp(abs(dot(nv, VIEW)), 0.0, 1.0);
	base = mix(base, core_color.rgb, pow(facing, core_power) * core_color.a);
	float age = v_custom.y;
	base *= mix(vec3(1.0), vfx_ramp(ramp_tex, age), ramp_by_age);
	base *= 1.0 + (v_seed - 0.5) * variation;
	float fr = pow(1.0 - facing, rim_power);
	base += rim_color.rgb * fr * rim_amount;
	float ol = outline_width > 0.0001 ? 1.0 - smoothstep(outline_width * 0.45, outline_width, facing) : 0.0;
	base = mix(base, base * outline_color.rgb, ol * outline_color.a);

	float thr = clamp(1.0 - COLOR.a + erosion_bias, 0.0, 1.0);
	float en = clamp((vfx_fbm3(v_obj * erosion_scale + v_seed * 17.0) - 0.22) / 0.56, 0.0, 1.0);
	en = mix(en, en * 0.35 + facing * 0.65, erosion_facing);
	if (en < thr) {
		discard;
	}
	if (thr > 0.001 && edge_width > 0.0001) {
		float edge = 1.0 - smoothstep(thr, thr + edge_width, en);
		base = mix(base, edge_color.rgb, edge * edge_color.a);
	}
	float e = mix(emission, mix(1.0, emission, 1.0 - age), emission_falloff);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	// LDR: colors past 1.0 clip toward white, so keep most of the hue and let the glow do the rest
	e = 1.0 + (e - 1.0) * 0.4;
#endif
	ALBEDO = base * COLOR.rgb * e;
}
