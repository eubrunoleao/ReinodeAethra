shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, diffuse_burley;
// Água estilizada: ondas pintadas, fresnel, espuma nas margens.

uniform vec3 shallow_color : source_color = vec3(0.18, 0.76, 0.72);
uniform vec3 deep_color : source_color = vec3(0.03, 0.22, 0.40);
uniform vec3 foam_color : source_color = vec3(0.95, 0.99, 0.98);
uniform float wave_speed = 0.55;
uniform float wave_strength = 0.18;
uniform float wave_scale = 0.05;
uniform float foam_width = 1.6;
uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;

varying float v_wave;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w = sin(wp.x * wave_scale + TIME * wave_speed)
			* cos(wp.z * wave_scale * 0.9 + TIME * wave_speed * 0.8);
	float w2 = sin((wp.x + wp.z) * wave_scale * 2.1 + TIME * wave_speed * 1.7);
	VERTEX.y += (w + w2 * 0.35) * wave_strength;
	v_wave = w;
}

void fragment() {
	float f_inv = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fresnel = f_inv * f_inv * f_inv;
	float depth_raw = texture(depth_tex, SCREEN_UV).x;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth_raw);
	vec4 view_pos = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	view_pos.xyz /= view_pos.w;
	float scene_depth = -view_pos.z;
	float water_depth = scene_depth + VERTEX.z;
	float shore = 1.0 - smoothstep(0.0, foam_width, max(water_depth, 0.0));
	vec3 col = mix(shallow_color, deep_color, clamp(fresnel + water_depth * 0.02, 0.0, 1.0));
	col = mix(col, foam_color, shore * 0.85);
	ALBEDO = col;
	ROUGHNESS = mix(0.08, 0.5, shore);
	METALLIC = 0.0;
	SPECULAR = 0.55;
	ALPHA = mix(0.68, 0.92, shore);
	NORMAL = normalize(NORMAL + vec3(v_wave, 0.0, v_wave) * 0.15);
}
