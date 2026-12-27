shader_type sky;
// Céu HDRI dinâmico de fantasia (Panorama HDR Float32 + Rayleigh/Mie + nuvens volumétricas):
// - Panorama equiretangular HDRI real (cirrus altos, profundidade celeste e radiância IBL para reflexos PBR)
// - Dispersão atmosférica Rayleigh/Mie com função de fase Henyey-Greenstein e faixa prismática crepuscular
// - Sol em HDR verdadeiro (> 4.0 de luminância para Bloom ACES e reflexos espelhados realistas)
// - Nuvens FBM em 3 oitavas iluminadas pelo sol com bordas prateadas + duas luas + Via Láctea + Aurora

uniform vec3 top_color : source_color = vec3(0.14, 0.42, 0.86);
uniform vec3 horizon_color : source_color = vec3(0.72, 0.86, 0.96);
uniform vec3 ground_color : source_color = vec3(0.46, 0.54, 0.62);
uniform vec3 sun_color : source_color = vec3(1.0, 0.93, 0.78);
uniform vec3 sun_dir = vec3(0.4, 0.55, 0.6);
uniform float sun_size = 0.9993;
uniform float cloud_amount : hint_range(0.0, 1.0) = 0.38;
uniform float cloud_scale = 2.8;
uniform float cloud_speed = 0.014;
uniform float night_factor : hint_range(0.0, 1.0) = 0.0;
uniform float aurora_intensity : hint_range(0.0, 1.0) = 0.40;
uniform float aurora_boost : hint_range(0.0, 2.2) = 1.0;
uniform float blood_moon_factor : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D hdri_panorama : filter_linear, repeat_enable;
uniform float hdri_exposure : hint_range(0.5, 2.5) = 1.12;
uniform float hdri_strength : hint_range(0.0, 1.0) = 0.74;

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

float fbm_cloud(vec2 p) {
	float v = 0.0;
	v += noise(p) * 0.56;
	v += noise(p * 2.13 + vec2(13.4, 7.1)) * 0.29;
	v += noise(p * 4.35 - vec2(5.2, 19.8)) * 0.15;
	return v;
}

// Função de fase Henyey-Greenstein para dispersão frontal realista de luz solar (Mie).
float hg_phase(float cos_theta, float g) {
	float g2 = g * g;
	float denom = max(1.0 + g2 - 2.0 * g * cos_theta, 0.001);
	return (1.0 - g2) / (4.0 * 3.14159265 * pow(denom, 1.5));
}

void sky() {
	float h = EYEDIR.y;
	vec3 sd = normalize(sun_dir);
	float cos_sun = dot(EYEDIR, sd);
	float s = max(cos_sun, 0.0);
	float sun_vis = smoothstep(-0.08, 0.12, sd.y);

	// Amostra do panorama HDRI equiretangular (cirrus sutis, luminosidade celeste e IBL real).
	vec2 eq_uv = vec2(atan(EYEDIR.z, EYEDIR.x) / 6.2831853 + 0.5, acos(clamp(h, -1.0, 1.0)) / 3.14159265);
	vec4 hdri_sample = texture(hdri_panorama, vec2(eq_uv.x + TIME * 0.0018, eq_uv.y));

	// Gradiente Rayleigh físico + modulação HDRI de profundidade atmosférica.
	float rayleigh_t = pow(smoothstep(0.0, 0.78, h), 0.72);
	vec3 col = mix(horizon_color, top_color, rayleigh_t);
	float hdri_sky_mod = mix(1.0, 0.86 + hdri_sample.r * 0.34, hdri_strength * smoothstep(-0.02, 0.35, h));
	col *= hdri_sky_mod;
	col = mix(ground_color, col, smoothstep(-0.08, 0.02, h));

	// Dispersão de luz Rayleigh/Mie e cinturão crepuscular prismático (ouro -> pêssego -> violeta).
	float horizon_band = exp(-max(h, 0.0) * 6.2) * smoothstep(-0.06, 0.06, h);
	float low_sun = clamp(1.0 - sd.y * 1.55, 0.0, 1.0) * sun_vis;
	vec3 mie_tint = mix(sun_color, vec3(1.0, 0.54, 0.22), low_sun * 0.76);
	float mie_fwd = clamp(hg_phase(cos_sun, 0.74) * 0.38, 0.0, 2.8);
	float mie_wide = clamp(hg_phase(cos_sun, 0.42) * 0.45, 0.0, 1.4);
	col += mie_tint * mie_wide * (0.24 + low_sun * 0.36) * sun_vis;
	col += mie_tint * mie_fwd * (0.34 + low_sun * 0.42) * sun_vis;
	// Faixa de dispersão cromática no pôr/nascer do sol ao longo do horizonte.
	vec3 belt_of_venus = mix(vec3(0.98, 0.56, 0.38), vec3(0.46, 0.38, 0.72), clamp((1.0 - s) * 0.9, 0.0, 1.0));
	col += belt_of_venus * horizon_band * low_sun * 0.24;

	// Disco solar em HDR real (alimenta ACES Bloom, IBL metálico e reflexos no lago!).
	float sun_disk = smoothstep(sun_size, 1.0, s);
	col += sun_color * sun_disk * (AT_CUBEMAP_PASS ? 3.2 : 4.8) * sun_vis;
	col += sun_color * pow(s, 36.0) * 0.58 * sun_vis;

	// Camada alta de nuvens cirrus do mapa HDRI (também presente no passe IBL para reflexos ricos!).
	if (h > 0.02) {
		float cirrus = hdri_sample.a * smoothstep(0.02, 0.26, h) * (0.35 + cloud_amount * 0.65) * hdri_strength;
		vec3 cirrus_day = mix(horizon_color * 1.04, sun_color * 1.35, 0.40 + low_sun * 0.45 + pow(s, 5.0) * 0.35);
		vec3 cirrus_night = vec3(0.14, 0.19, 0.32);
		col = mix(col, mix(cirrus_day, cirrus_night, night_factor * 0.88), clamp(cirrus * 0.44, 0.0, 0.48));
	}

	// Lua Maior prateada (ou Lua de Sangue carmesim ampliada durante o fenômeno!).
	vec3 m1_dir = -sd;
	float m1 = max(dot(EYEDIR, m1_dir), 0.0);
	float m1_edge = mix(0.9991, 0.9980, blood_moon_factor);
	vec3 m1_disk_col = mix(vec3(0.90, 0.94, 1.0), vec3(1.0, 0.14, 0.10), blood_moon_factor);
	vec3 m1_halo_col = mix(vec3(0.45, 0.62, 0.94), vec3(0.95, 0.12, 0.08), blood_moon_factor);
	col += m1_disk_col * smoothstep(m1_edge, m1_edge + 0.0005, m1) * mix(1.45, 2.20, blood_moon_factor) * night_factor;
	col += m1_halo_col * pow(m1, mix(32.0, 14.0, blood_moon_factor)) * mix(0.36, 0.70, blood_moon_factor) * night_factor;
	col += vec3(0.32, 0.03, 0.04) * blood_moon_factor * night_factor * (1.0 - smoothstep(-0.02, 0.55, h));

	// Segunda Lua menor (Lua Arcana azul-turquesa) em órbita deslocada.
	vec3 m2_dir = normalize(vec3(m1_dir.x * 0.68 + m1_dir.z * 0.62, max(m1_dir.y * 0.72, 0.0) + 0.28, m1_dir.z * 0.68 - m1_dir.x * 0.62));
	float m2 = max(dot(EYEDIR, m2_dir), 0.0);
	float m2_vis = smoothstep(0.02, 0.18, m2_dir.y) * night_factor;
	col += vec3(0.62, 0.94, 0.98) * smoothstep(0.99962, 0.99985, m2) * 1.25 * m2_vis;
	col += vec3(0.32, 0.72, 0.92) * pow(m2, 64.0) * 0.28 * m2_vis;

	// Estrelas, Via Láctea HDRI, Aurora Boreal, estrelas cadentes e nuvens cúmulos volumétricas.
	if (!AT_CUBEMAP_PASS) {
		if (night_factor > 0.05 && h > 0.04) {
			// Faixa nebulosa da Via Láctea enriquecida pelo canal azul do panorama HDRI.
			float mw_axis = abs(EYEDIR.x * 0.62 + EYEDIR.z * 0.52 - EYEDIR.y * 0.35);
			float mw_band = exp(-mw_axis * mw_axis * 11.0) * smoothstep(0.06, 0.42, h);
			float mw_dust = fbm_cloud(EYEDIR.xz / (h + 0.35) * 3.5);
			vec3 mw_col = mix(vec3(0.18, 0.26, 0.48), vec3(0.42, 0.28, 0.56), mw_dust) * (0.85 + hdri_sample.b * 0.55);
			col += mw_col * mw_band * smoothstep(0.34, 0.78, mw_dust) * night_factor * (1.0 - blood_moon_factor * 0.6) * 0.42;

			// Estrelas cintilantes em duas escalas (principais + fundo denso).
			vec2 star_uv = floor(EYEDIR.xz / (h + 0.15) * 145.0);
			float st = hash(star_uv);
			if (st > 0.988) {
				float twinkle = 0.60 + 0.40 * sin(TIME * 2.6 + st * 95.0);
				vec3 scol = mix(vec3(0.82, 0.90, 1.0), vec3(1.0, 0.92, 0.74), fract(st * 37.0));
				float bright = st > 0.996 ? 1.55 : 0.78;
				col += scol * bright * twinkle * night_factor * smoothstep(0.05, 0.28, h);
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
				vec3 a_col = mix(vec3(0.14, 1.0, 0.74), vec3(0.68, 0.32, 1.0), clamp(auv.y - 0.85, 0.0, 1.0));
				col += a_col * a_mask * 0.86;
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
					col += vec3(0.95, 0.98, 1.0) * tail * fade * night_factor * 1.65;
				}
			}
		}

		// Nuvens cúmulos volumétricas com espalhamento solar (silver-lining HDR) e sombra na base.
		if (h > 0.015) {
			vec2 drift = vec2(TIME * cloud_speed, TIME * cloud_speed * 0.35);
			vec2 uv = EYEDIR.xz / (h + 0.20) * cloud_scale + drift;
			float n = fbm_cloud(uv);
			vec2 sun_off = normalize(sd.xz + vec2(0.0001)) * 0.16;
			float n_sun = fbm_cloud(uv + sun_off);
			float cloud_mask = smoothstep(0.48, 0.78, n) * cloud_amount * smoothstep(0.015, 0.24, h);
			if (cloud_mask > 0.005) {
				float lit = clamp(0.55 + (n - n_sun) * 2.3 + pow(s, 4.0) * 0.45, 0.0, 1.0);
				vec3 c_day_lit = mix(vec3(1.02, 1.02, 1.04), sun_color * 1.18, 0.35 + low_sun * 0.48);
				vec3 c_day_shd = mix(horizon_color * 0.74, top_color * 0.70 + vec3(0.24), 0.50);
				vec3 c_day = mix(c_day_shd, c_day_lit, lit);
				vec3 c_night = mix(vec3(0.09, 0.12, 0.22), vec3(0.24, 0.30, 0.44), lit);
				vec3 cloud_col = mix(c_day, c_night, night_factor * 0.88);
				// Silver-lining (dispersão frontal HDR nas bordas finas das nuvens diante do sol).
				cloud_col += mie_tint * pow(s, 8.0) * (1.0 - smoothstep(0.58, 0.86, n)) * sun_vis * 0.78;
				col = mix(col, cloud_col, cloud_mask);
			}
		}
	}
	COLOR = col * hdri_exposure;
}
