shader_type sky;
// Céu pintado dinâmico de fantasia:
// - Gradiente por bioma, posição real do sol e nuvens animadas
// - Duas luas estilizadas (Prateada + Lua Arcana azulada)
// - Estrelas cintilantes, estrelas cadentes ocasionais e Aurora Boreal no céu norte

uniform vec3 top_color : source_color = vec3(0.16, 0.44, 0.86);
uniform vec3 horizon_color : source_color = vec3(0.72, 0.86, 0.96);
uniform vec3 ground_color : source_color = vec3(0.52, 0.58, 0.64);
uniform vec3 sun_color : source_color = vec3(1.0, 0.93, 0.78);
uniform vec3 sun_dir = vec3(0.4, 0.55, 0.6);
uniform float sun_size = 0.9993;
uniform float cloud_amount : hint_range(0.0, 1.0) = 0.38;
uniform float cloud_scale = 3.0;
uniform float cloud_speed = 0.015;
uniform float night_factor : hint_range(0.0, 1.0) = 0.0;
uniform float aurora_intensity : hint_range(0.0, 1.0) = 0.40;
uniform float aurora_boost : hint_range(0.0, 2.2) = 1.0;
uniform float blood_moon_factor : hint_range(0.0, 1.0) = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void sky() {
	float h = EYEDIR.y;
	vec3 col = mix(horizon_color, top_color, smoothstep(0.0, 0.65, h));
	col = mix(ground_color, col, smoothstep(-0.08, 0.02, h));

	vec3 sd = normalize(sun_dir);
	float s = max(dot(EYEDIR, sd), 0.0);
	float sun_vis = smoothstep(-0.08, 0.12, sd.y);
	col += sun_color * smoothstep(sun_size, 1.0, s) * 1.35 * sun_vis;
	col += sun_color * pow(s, 24.0) * 0.35 * sun_vis;

	// Lua Maior prateada (ou Lua de Sangue carmesim ampliada durante o fenômeno!).
	vec3 m1_dir = -sd;
	float m1 = max(dot(EYEDIR, m1_dir), 0.0);
	float m1_edge = mix(0.9991, 0.9980, blood_moon_factor);
	vec3 m1_disk_col = mix(vec3(0.84, 0.90, 1.0), vec3(1.0, 0.14, 0.10), blood_moon_factor);
	vec3 m1_halo_col = mix(vec3(0.45, 0.60, 0.90), vec3(0.95, 0.12, 0.08), blood_moon_factor);
	col += m1_disk_col * smoothstep(m1_edge, m1_edge + 0.0005, m1) * mix(1.05, 1.65, blood_moon_factor) * night_factor;
	col += m1_halo_col * pow(m1, mix(34.0, 14.0, blood_moon_factor)) * mix(0.28, 0.62, blood_moon_factor) * night_factor;
	// Rubor carmesim sutil no horizonte durante a Lua de Sangue.
	col += vec3(0.32, 0.03, 0.04) * blood_moon_factor * night_factor * (1.0 - smoothstep(-0.02, 0.55, h));

	// Segunda Lua menor (Lua Arcana azul-turquesa) em órbita deslocada.
	vec3 m2_dir = normalize(vec3(m1_dir.x * 0.68 + m1_dir.z * 0.62, max(m1_dir.y * 0.72, 0.0) + 0.28, m1_dir.z * 0.68 - m1_dir.x * 0.62));
	float m2 = max(dot(EYEDIR, m2_dir), 0.0);
	float m2_vis = smoothstep(0.02, 0.18, m2_dir.y) * night_factor;
	col += vec3(0.62, 0.94, 0.98) * smoothstep(0.99962, 0.99985, m2) * 0.95 * m2_vis;
	col += vec3(0.32, 0.72, 0.92) * pow(m2, 64.0) * 0.24 * m2_vis;

	// Estrelas, Aurora Boreal, estrelas cadentes e nuvens só no passe visível da câmera.
	if (!AT_CUBEMAP_PASS) {
		if (night_factor > 0.05 && h > 0.06) {
			// Estrelas cintilantes em duas escalas.
			vec2 star_uv = floor(EYEDIR.xz / (h + 0.15) * 145.0);
			float st = hash(star_uv);
			if (st > 0.991) {
				float twinkle = 0.62 + 0.38 * sin(TIME * 2.6 + st * 95.0);
				vec3 scol = mix(vec3(0.84, 0.90, 1.0), vec3(1.0, 0.92, 0.76), fract(st * 37.0));
				col += scol * twinkle * night_factor * smoothstep(0.06, 0.32, h);
			}

			// Aurora Boreal estilizada em duas cortinas ondulando no céu norte (-Z).
			float north_mask = smoothstep(0.38, -0.32, EYEDIR.z) * smoothstep(0.06, 0.26, h) * (1.0 - smoothstep(0.58, 0.90, h));
			float eff_aurora = aurora_intensity * aurora_boost * (1.0 - blood_moon_factor * 0.85);
			if (eff_aurora > 0.02 && north_mask > 0.01) {
				vec2 auv = vec2(EYEDIR.x / (h + 0.25) * 2.1, h * 3.8);
				float wave = sin(auv.x * 2.4 + TIME * 0.28 + noise(vec2(auv.x * 1.5, TIME * 0.12)) * 3.5);
				float ribbon1 = exp(-pow(abs(auv.y - 1.35 - wave * 0.32), 2.0) * 7.0);
				float wave2 = cos(auv.x * 3.1 - TIME * 0.22 + noise(vec2(auv.x * 2.0, TIME * 0.16)) * 2.8);
				float ribbon2 = exp(-pow(abs(auv.y - 1.88 - wave2 * 0.28), 2.0) * 9.0) * max(aurora_boost - 0.7, 0.0);
				float rays = 0.55 + 0.45 * noise(vec2(auv.x * 7.5 + TIME * 0.35, auv.y * 1.4));
				float a_mask = (ribbon1 + ribbon2 * 0.75) * rays * north_mask * night_factor * eff_aurora;
				vec3 a_col = mix(vec3(0.16, 0.98, 0.72), vec3(0.66, 0.34, 1.0), clamp(auv.y - 0.85, 0.0, 1.0));
				col += a_col * a_mask * 0.68;
			}

			// Estrela cadente sutil a cada ~9 segundos no céu alto.
			float cycle = floor(TIME / 9.0);
			float phase = fract(TIME / 9.0);
			if (phase < 0.11 && h > 0.18) {
				float u = phase / 0.11;
				vec2 sky_p = EYEDIR.xz / (h + 0.25);
				vec2 start_p = vec2(hash(vec2(cycle, 1.3)) * 1.8 - 0.9, hash(vec2(cycle, 4.7)) * 1.6 - 0.8);
				vec2 dir_p = normalize(vec2(hash(vec2(cycle, 7.1)) - 0.5, hash(vec2(cycle, 9.2)) - 0.5));
				vec2 head = start_p + dir_p * (u * 0.65);
				vec2 rel = sky_p - head;
				float along = dot(rel, -dir_p);
				float perp = abs(rel.x * dir_p.y - rel.y * dir_p.x);
				if (along >= 0.0 && along < 0.18 && perp < 0.0045) {
					float tail = (1.0 - along / 0.18) * (1.0 - perp / 0.0045);
					float fade = sin(u * 3.14159);
					col += vec3(0.95, 0.98, 1.0) * tail * fade * night_factor * 1.5;
				}
			}
		}

		// Nuvens estilizadas deslizando suavemente no céu.
		if (h > 0.02) {
			vec2 drift = vec2(TIME * cloud_speed, TIME * cloud_speed * 0.35);
			vec2 uv = EYEDIR.xz / (h + 0.18) * cloud_scale + drift;
			float n = noise(uv) * 0.65 + noise(uv * 2.1 - drift * 0.5) * 0.35;
			float clouds = smoothstep(0.54, 0.84, n) * cloud_amount * smoothstep(0.02, 0.25, h);
			vec3 cloud_col = mix(vec3(0.96, 0.97, 1.0), vec3(0.18, 0.22, 0.34), night_factor * 0.85);
			col = mix(col, cloud_col, clouds);
		}
	}
	COLOR = col;
}
