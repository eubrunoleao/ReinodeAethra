shader_type sky;
// Céu pintado dinâmico: acompanha bioma, posição real do sol, nuvens animadas e estrelas à noite.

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

	// Lua suave no lado oposto durante a noite.
	float m = max(dot(EYEDIR, -sd), 0.0);
	col += vec3(0.75, 0.85, 1.0) * smoothstep(0.9994, 1.0, m) * 0.9 * night_factor;
	col += vec3(0.45, 0.58, 0.85) * pow(m, 36.0) * 0.25 * night_factor;

	// Estrelas e nuvens só no passe visível da câmera (pula no cubemap de radiância -> ~5x mais leve na GPU).
	if (!AT_CUBEMAP_PASS) {
		// Estrelas sutis acima do horizonte à noite.
		if (night_factor > 0.05 && h > 0.08) {
			vec2 star_uv = floor(EYEDIR.xz / (h + 0.15) * 140.0);
			float st = hash(star_uv);
			if (st > 0.992) {
				float twinkle = 0.65 + 0.35 * sin(TIME * 2.5 + st * 90.0);
				col += vec3(0.85, 0.92, 1.0) * twinkle * night_factor * smoothstep(0.08, 0.35, h);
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
