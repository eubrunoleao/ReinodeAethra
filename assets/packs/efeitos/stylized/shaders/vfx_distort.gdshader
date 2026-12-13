shader_type spatial;
// Screen-space refraction: shockwave lens (pushes the picture outward from the particle center)
// or heat haze (noise wobble). Give materials using it render_priority -1 so it draws before the
// glowing layers and never hides them.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "vfx_common.gdshaderinc"

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
// 1 = face the camera (quad heat haze), 0 = use the mesh as is (ring / dome shockwave)
uniform int billboard : hint_range(0, 1) = 0;
uniform sampler2D mask_tex : hint_default_white, filter_linear_mipmap, repeat_disable;
uniform vec4 u_band = vec4(-1.0, 0.0, 1.0, 2.0);
uniform vec4 v_band = vec4(-1.0, 0.0, 1.0, 2.0);
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec2 noise_tiling = vec2(2.0);
uniform vec2 noise_scroll = vec2(0.0, 0.6);
uniform float strength : hint_range(0.0, 0.2) = 0.03;
// 1 = push outward from the particle center, 0 = noise wobble
uniform float radial : hint_range(0.0, 1.0) = 1.0;

varying vec3 v_dir;
varying vec2 v_custom;

void vertex() {
	v_custom = INSTANCE_CUSTOM.xy;
	if (billboard > 0) {
		MODELVIEW_MATRIX = VIEW_MATRIX * vfx_billboard(MODEL_MATRIX, INV_VIEW_MATRIX, 1);
		MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	}
	v_dir = (MODELVIEW_MATRIX * vec4(VERTEX, 0.0)).xyz;
}

void fragment() {
	float m = texture(mask_tex, UV).r * vfx_band(UV.x, u_band) * vfx_band(UV.y, v_band) * COLOR.a;
	vec2 dir = v_dir.xy / max(length(v_dir.xy), 1e-4) * vec2(-1.0, 1.0);
	vec2 nz = vec2(texture(noise_tex, UV * noise_tiling + noise_scroll * TIME).r,
			texture(noise_tex, UV * noise_tiling * 1.37 + vec2(0.37, 0.71) - noise_scroll * TIME).r) - 0.5;
	vec2 off = mix(nz * 2.0, dir, radial) * strength * m;
	ALBEDO = textureLod(screen_tex, SCREEN_UV + off, 0.0).rgb;
	ALPHA = smoothstep(0.0, 0.04, m);
}
