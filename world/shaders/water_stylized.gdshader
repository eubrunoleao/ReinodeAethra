shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, diffuse_burley;
// Água estilizada dinâmica:
// - Ondas no mar/lago e correnteza direcional real nos rios (UV.y)
// - Espuma nas margens (depth buffer + borda de rio) e corredeiras/cachoeiras (COLOR.r)
// - Reflexo estilizado do sol/lua e escurecimento sincronizado com o ciclo dia/noite

uniform vec3 shallow_color : source_color = vec3(0.18, 0.76, 0.72);
uniform vec3 deep_color : source_color = vec3(0.03, 0.22, 0.40);
uniform vec3 foam_color : source_color = vec3(0.95, 0.99, 0.98);
uniform float wave_speed = 0.55;
uniform float wave_strength = 0.18;
uniform float wave_scale = 0.05;
uniform float foam_width = 1.6;
uniform float is_river = 0.0;
uniform float flow_speed = 0.0;
uniform float night_factor : hint_range(0.0, 1.0) = 0.0;
uniform vec3 sun_dir = vec3(0.4, 0.55, 0.6);
uniform vec3 sun_color : source_color = vec3(1.0, 0.93, 0.78);
uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;

varying float v_wave;
varying vec3 v_world_pos;
varying vec2 v_uv;
varying vec2 v_river_data; // x = corredeira/declive [0..1], y = borda do rio [0..1]

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w;
	if (is_river > 0.5) {
		float flow = TIME * max(flow_speed, 0.2);
		w = sin(UV.y * 12.0 - flow * 3.8 + UV.x * 4.5) * 0.65
				+ cos(UV.y * 23.0 - flow * 6.2 - UV.x * 7.0) * 0.35;
		float rapid_boost = 1.0 + COLOR.r * 1.6;
		VERTEX.y += w * wave_strength * 0.55 * rapid_boost;
	} else {
		float w1 = sin(wp.x * wave_scale + TIME * wave_speed)
				* cos(wp.z * wave_scale * 0.9 + TIME * wave_speed * 0.8);
		float w2 = sin((wp.x + wp.z) * wave_scale * 2.1 + TIME * wave_speed * 1.7);
		w = w1 + w2 * 0.35;
		VERTEX.y += w * wave_strength;
	}
	v_wave = w;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_uv = UV;
	v_river_data = COLOR.rg;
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

	// Correnteza e espuma de corredeira/cachoeira nos rios.
	float flow_foam = 0.0;
	float ripple_shift = v_wave;
	if (is_river > 0.5) {
		float flow = TIME * max(flow_speed, 0.2);
		float rapids = clamp(v_river_data.x, 0.0, 1.0);
		float bank_edge = clamp(v_river_data.y, 0.0, 1.0);
		float streak1 = sin(v_uv.x * 16.0 + sin(v_uv.y * 5.0 - flow * 2.1) * 1.8) * 0.5 + 0.5;
		float streak2 = sin(v_uv.y * 14.0 - flow * 4.4 + v_uv.x * 6.0) * 0.5 + 0.5;
		float flow_lines = smoothstep(0.68, 0.94, streak1 * 0.55 + streak2 * 0.55);
		float bank_foam = bank_edge * smoothstep(0.45, 0.85, streak2) * 0.55;
		float cascade_foam = rapids * (0.45 + 0.55 * smoothstep(0.28, 0.76, streak2 + streak1 * 0.4));
		flow_foam = clamp(flow_lines * 0.22 + bank_foam + cascade_foam, 0.0, 1.0);
		ripple_shift = v_wave * 0.8 + (streak2 - 0.5) * (0.45 + rapids * 0.85);
	}

	// Adaptação cromática ao ciclo dia/noite (escurece suavemente sob a lua).
	float day_mul = mix(1.0, 0.28, night_factor);
	vec3 night_tint = vec3(0.75, 0.86, 1.15);
	vec3 sh_col = shallow_color * mix(vec3(1.0), night_tint, night_factor) * day_mul;
	vec3 dp_col = deep_color * mix(vec3(1.0), night_tint, night_factor) * day_mul;
	vec3 fm_col = foam_color * mix(1.0, 0.42, night_factor);

	float total_foam = clamp(max(shore * 0.85, flow_foam), 0.0, 1.0);
	vec3 col = mix(sh_col, dp_col, clamp(fresnel + water_depth * 0.02, 0.0, 1.0));
	col = mix(col, fm_col, total_foam);

	// Brilho especular estilizado do sol/lua na superfície da água.
	vec3 wn = normalize(vec3(ripple_shift * 0.14, 1.0, ripple_shift * 0.12));
	vec3 wview = normalize(CAMERA_POSITION_WORLD - v_world_pos);
	vec3 ldir = normalize(sun_dir.y >= 0.02 ? sun_dir : -sun_dir);
	vec3 half_v = normalize(ldir + wview);
	float glint = pow(max(dot(wn, half_v), 0.0), 72.0);
	vec3 glint_col = mix(sun_color, vec3(0.55, 0.72, 1.0), night_factor);
	col += glint_col * glint * mix(0.65, 0.28, night_factor) * (1.0 - total_foam * 0.7);

	ALBEDO = clamp(col, vec3(0.0), vec3(1.5));
	ROUGHNESS = mix(0.08, 0.55, total_foam);
	METALLIC = 0.0;
	SPECULAR = mix(0.58, 0.18, total_foam);
	ALPHA = mix(0.70, 0.94, total_foam);
	NORMAL = normalize(NORMAL + vec3(ripple_shift, 0.0, ripple_shift) * 0.15);
}
