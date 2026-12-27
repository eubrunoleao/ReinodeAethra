shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, diffuse_burley;
// Água estilizada cristalina de alta qualidade:
// - Ondas multi-direcionais no oceano/lago e correnteza direcional nos rios
// - Cáusticas luminosas animadas em águas rasas
// - Absorção exponencial por profundidade (turquesa translúcido -> azul profundo)
// - Espuma de ondas quebrando na costa e corredeiras/cachoeiras nos rios
// - Reflexo Fresnel do céu sincronizado + centelha nítida do sol/lua

uniform vec3 shallow_color : source_color = vec3(0.14, 0.78, 0.76);
uniform vec3 deep_color : source_color = vec3(0.02, 0.20, 0.42);
uniform vec3 foam_color : source_color = vec3(0.96, 0.99, 1.0);
uniform vec3 sky_top_color : source_color = vec3(0.16, 0.46, 0.88);
uniform vec3 sky_horizon_color : source_color = vec3(0.70, 0.86, 0.96);
uniform float wave_speed = 0.55;
uniform float wave_strength = 0.18;
uniform float wave_scale = 0.05;
uniform float foam_width = 2.0;
uniform float is_river = 0.0;
uniform float flow_speed = 0.0;
uniform float night_factor : hint_range(0.0, 1.0) = 0.0;
uniform vec3 sun_dir = vec3(0.4, 0.55, 0.6);
uniform vec3 sun_color : source_color = vec3(1.0, 0.93, 0.78);
uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;
// Reflexo planar em tempo real (ativo nos lagos: espelha Yggdrasil, montanhas, barcos e céu HDRI).
uniform sampler2D planar_reflection_tex : source_color, hint_default_black, filter_linear;
uniform float planar_reflection_strength : hint_range(0.0, 1.0) = 0.0;
uniform float planar_distortion : hint_range(0.0, 0.12) = 0.032;

varying float v_wave;
varying vec3 v_world_pos;
varying vec2 v_uv;
varying vec2 v_river_data; // x = corredeira/declive [0..1], y = borda do rio [0..1]

float caustic_web(vec2 p, float t) {
	vec2 p1 = p * 0.42 + vec2(t * 0.28, -t * 0.19);
	vec2 p2 = p * 0.58 + vec2(-t * 0.22, t * 0.31);
	float c1 = abs(sin(p1.x + cos(p1.y * 1.3)) + cos(p1.y + sin(p1.x * 1.2)));
	float c2 = abs(sin(p2.x - cos(p2.y * 1.1)) + cos(p2.y + sin(p2.x * 1.4)));
	float web = 1.0 - smoothstep(0.08, 0.65, min(c1, c2));
	return web * web;
}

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
		float w2 = sin((wp.x * 0.7 + wp.z * 0.7) * wave_scale * 2.1 + TIME * wave_speed * 1.7);
		float w3 = cos((wp.x * 0.6 - wp.z * 0.8) * wave_scale * 3.2 - TIME * wave_speed * 1.3);
		w = w1 * 0.65 + w2 * 0.25 + w3 * 0.15;
		VERTEX.y += w * wave_strength;
	}
	v_wave = w;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_uv = UV;
	v_river_data = COLOR.rg;
}

void fragment() {
	float depth_raw = texture(depth_tex, SCREEN_UV).x;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth_raw);
	vec4 view_pos = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	view_pos.xyz /= view_pos.w;
	float scene_depth = -view_pos.z;
	float water_depth = max(scene_depth + VERTEX.z, 0.0);

	// Espuma costeira animada em faixas suaves que lambem a praia.
	float wave_lap = sin(water_depth * 5.2 - TIME * 2.4 + v_world_pos.x * 0.12 + v_world_pos.z * 0.10) * 0.5 + 0.5;
	float shore_edge = 1.0 - smoothstep(0.0, foam_width * 0.45, water_depth);
	float shore_band = (1.0 - smoothstep(0.0, foam_width, water_depth)) * smoothstep(0.45, 0.85, wave_lap) * 0.72;
	float shore = clamp(max(shore_edge * 0.92, shore_band), 0.0, 1.0);

	// Normais analíticas multi-direcionais para ondulação realista na superfície.
	vec2 wp_xz = v_world_pos.xz;
	float t_w = TIME * max(wave_speed, 0.35);
	float nx;
	float nz;
	float flow_foam = 0.0;
	if (is_river > 0.5) {
		float flow = TIME * max(flow_speed, 0.2);
		float rapids = clamp(v_river_data.x, 0.0, 1.0);
		float bank_edge = clamp(v_river_data.y, 0.0, 1.0);
		float streak1 = sin(v_uv.x * 16.0 + sin(v_uv.y * 5.0 - flow * 2.1) * 1.8) * 0.5 + 0.5;
		float streak2 = sin(v_uv.y * 14.0 - flow * 4.4 + v_uv.x * 6.0) * 0.5 + 0.5;
		float flow_lines = smoothstep(0.66, 0.93, streak1 * 0.55 + streak2 * 0.55);
		float bank_foam = bank_edge * smoothstep(0.42, 0.84, streak2) * 0.58;
		float cascade_foam = rapids * (0.48 + 0.52 * smoothstep(0.25, 0.74, streak2 + streak1 * 0.4));
		flow_foam = clamp(flow_lines * 0.24 + bank_foam + cascade_foam, 0.0, 1.0);
		nx = cos(v_uv.x * 18.0 + flow * 2.2) * (0.12 + rapids * 0.14);
		nz = cos(v_uv.y * 16.0 - flow * 4.6) * (0.14 + rapids * 0.16);
	} else {
		nx = cos(wp_xz.x * 0.26 + t_w * 1.6) * 0.09
		   + cos((wp_xz.x * 0.7 + wp_xz.y * 0.5) * 0.58 - t_w * 2.3) * 0.06;
		nz = sin(wp_xz.y * 0.24 - t_w * 1.4) * 0.09
		   + sin((wp_xz.y * 0.8 - wp_xz.x * 0.4) * 0.62 + t_w * 2.1) * 0.06;
	}

	vec3 wn = normalize(vec3(nx, 1.0, nz));
	vec3 wview = normalize(CAMERA_POSITION_WORLD - v_world_pos);
	float f_inv = 1.0 - clamp(dot(wn, wview), 0.0, 1.0);
	float fresnel = pow(f_inv, 3.2);

	// Adaptação cromática ao ciclo dia/noite e profundidade óptica real.
	float day_mul = mix(1.0, 0.26, night_factor);
	vec3 night_tint = vec3(0.72, 0.86, 1.18);
	vec3 sh_col = shallow_color * mix(vec3(1.0), night_tint, night_factor) * day_mul;
	vec3 dp_col = deep_color * mix(vec3(1.0), night_tint, night_factor) * day_mul;
	vec3 fm_col = foam_color * mix(1.0, 0.44, night_factor);

	float depth_absorb = 1.0 - exp(-water_depth * 0.16);
	vec3 water_col = mix(sh_col, dp_col, clamp(depth_absorb * 0.88 + fresnel * 0.25, 0.0, 1.0));

	// Cáusticas brilhantes com dispersão cromática RGB sutil nas águas rasas e claras.
	float shallow_mask = exp(-water_depth * 0.34) * (1.0 - night_factor * 0.72);
	if (shallow_mask > 0.02) {
		vec2 cp = wp_xz + wn.xz * 2.5;
		float cr = caustic_web(cp + vec2(0.07, 0.04), TIME);
		float cg = caustic_web(cp, TIME);
		float cb = caustic_web(cp - vec2(0.07, 0.04), TIME);
		vec3 caust_rgb = vec3(cr, cg, cb);
		water_col += mix(sh_col, vec3(0.78, 0.98, 0.96), 0.62) * caust_rgb * shallow_mask * 0.40;
	}

	// Dispersão subsuperficial da luz solar (SSS) atravessando cristas de onda translúcidas.
	vec3 ldir = normalize(sun_dir.y >= 0.02 ? sun_dir : -sun_dir);
	float sss_view = pow(clamp(dot(wview, normalize(-ldir + wn * 0.42)), 0.0, 1.0), 3.6);
	float sss_wave = clamp(0.32 + max(v_wave, 0.0) * 0.85, 0.0, 1.2) * (1.0 - night_factor * 0.82);
	water_col += mix(sh_col, vec3(0.24, 0.95, 0.82), 0.55) * sss_view * sss_wave * 0.34;

	// Reflexo Fresnel: combina gradiente do céu + Reflexo Planar real nos lagos!
	vec3 sky_refl = mix(sky_top_color, sky_horizon_color, clamp(fresnel * 1.35 + 0.15, 0.0, 1.0));
	vec3 refl_col = sky_refl;
	float refl_mix = clamp(fresnel * 0.68, 0.0, 0.68);
	if (planar_reflection_strength > 0.01) {
		vec2 dist_uv = wn.xz * planar_distortion * clamp(water_depth * 0.45, 0.16, 1.0);
		vec2 refl_uv = clamp(vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y) + dist_uv, vec2(0.002), vec2(0.998));
		vec3 planar_col = texture(planar_reflection_tex, refl_uv).rgb;
		// Desvanecimento suave nas bordas da tela para evitar artefatos de distorção.
		vec2 edge_d = min(refl_uv, 1.0 - refl_uv);
		float edge_fade = smoothstep(0.005, 0.06, min(edge_d.x, edge_d.y));
		float p_blend = planar_reflection_strength * edge_fade;
		refl_col = mix(sky_refl, planar_col, p_blend);
		refl_mix = clamp(mix(0.24, 0.88, fresnel) * mix(0.68, 1.0, p_blend), 0.0, 0.88);
	}
	water_col = mix(water_col, refl_col, refl_mix);

	float total_foam = clamp(max(shore, flow_foam), 0.0, 1.0);
	vec3 col = mix(water_col, fm_col, total_foam);

	// Brilho especular duplo do sol/lua (faísca nítida + reflexo amplo quente).
	vec3 half_v = normalize(ldir + wview);
	float ndh = max(dot(wn, half_v), 0.0);
	float glint_sharp = pow(ndh, 140.0);
	float glint_broad = pow(ndh, 24.0) * 0.22;
	vec3 glint_col = mix(sun_color, vec3(0.58, 0.76, 1.0), night_factor);
	col += glint_col * (glint_sharp * 1.15 + glint_broad) * mix(0.85, 0.35, night_factor) * (1.0 - total_foam * 0.75);

	ALBEDO = clamp(col, vec3(0.0), vec3(1.6));
	ROUGHNESS = mix(0.06, 0.54, total_foam);
	METALLIC = 0.04;
	SPECULAR = mix(0.72, 0.18, total_foam);
	ALPHA = clamp(mix(0.64, 0.95, clamp(depth_absorb * 0.55 + fresnel * 0.45 + total_foam * 0.75, 0.0, 1.0)), 0.58, 0.96);
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
}
