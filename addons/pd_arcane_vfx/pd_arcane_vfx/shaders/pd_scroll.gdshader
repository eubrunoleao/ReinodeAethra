shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
// Pixel Dreamer VFX: grayscale texture scrolled over time, tinted, optional fresnel rim.
uniform sampler2D mask : hint_default_black, repeat_enable;
uniform vec4 tint : source_color = vec4(0.6, 0.35, 1.0, 1.0);
uniform float intensity = 2.0;
uniform vec2 uv_scale = vec2(1.0, 1.0);
uniform vec2 scroll = vec2(0.0, 0.3);
uniform float fresnel_power = 0.0; // 0 = off · 2-4 = glowing rim (shields)
uniform float edge_fade = 0.0;     // fade near UV.y = 0 and 1 (beams)

void fragment() {
	float v = texture(mask, UV * uv_scale + scroll * TIME).r;
	if (fresnel_power > 0.0) {
		v = v * 0.6 + pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), fresnel_power);
	}
	if (edge_fade > 0.0) {
		v *= smoothstep(0.0, edge_fade, UV.y) * smoothstep(0.0, edge_fade, 1.0 - UV.y);
	}
	ALBEDO = tint.rgb * intensity;
	ALPHA = clamp(v, 0.0, 1.0);
}
