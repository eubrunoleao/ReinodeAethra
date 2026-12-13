// Tidebone VFX - fixed quad with a flipbook that plays once over the particle's life (additive).
// Use with GPUParticles3D; the frame follows the particle age (INSTANCE_CUSTOM.y = 0..1).
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D tex : source_color, filter_linear_mipmap, hint_default_white;
uniform int frames_h = 1;
uniform int frames_v = 1;
varying float frame_idx;

void vertex() {
	frame_idx = INSTANCE_CUSTOM.y;
}

void fragment() {
	int n = frames_h * frames_v;
	int f = clamp(int(floor(frame_idx * float(n))), 0, n - 1);
	vec2 cell = vec2(float(f % frames_h), float(f / frames_h));
	vec2 uv = (UV + cell) / vec2(float(frames_h), float(frames_v));
	vec4 t = texture(tex, uv);
	ALBEDO = COLOR.rgb * t.rgb;
	ALPHA = COLOR.a * t.a;
}
