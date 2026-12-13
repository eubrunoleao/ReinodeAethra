shader_type spatial;
// Glowing ribbon for VFXTrail and VFXLightning: hot core + soft glow across UV.y, fading along
// UV.x (0 = head, 1 = tail). Vertex color alpha carries per-point fade and lightning flicker.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec4 core_color : source_color = vec4(1.0);
uniform vec4 glow_color : source_color = vec4(0.35, 0.6, 1.0, 1.0);
uniform float core_width : hint_range(0.0, 1.0) = 0.18;
uniform float glow_falloff : hint_range(0.3, 8.0) = 2.5;
uniform float emission : hint_range(0.0, 32.0) = 3.0;
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec2 noise_tiling = vec2(3.0, 1.0);
uniform vec2 noise_scroll = vec2(-2.0, 0.0);
uniform float noise_amount : hint_range(0.0, 1.0) = 0.3;
// fade toward the tail (0 = none)
uniform float tail_power : hint_range(0.0, 6.0) = 1.2;
uniform float head_softness : hint_range(0.0, 0.5) = 0.03;

void fragment() {
	float v = abs(UV.y - 0.5) * 2.0;
	float core = 1.0 - smoothstep(core_width * 0.5, max(core_width, 0.001), v);
	float glow = pow(clamp(1.0 - v, 0.0, 1.0), glow_falloff);
	float n = texture(noise_tex, UV * noise_tiling + noise_scroll * TIME).r;
	glow *= mix(1.0, n * 1.6, noise_amount);
	float along = pow(clamp(1.0 - UV.x, 0.0, 1.0), tail_power) * smoothstep(0.0, max(head_softness, 0.0001), UV.x + 0.0001);
	vec3 col = mix(glow_color.rgb * glow, core_color.rgb, core);
	ALBEDO = col * emission * COLOR.rgb;
	ALPHA = clamp(max(core, glow) * along * COLOR.a, 0.0, 1.0);
}
