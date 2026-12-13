shader_type sky;
// Céu pintado do continente: gradiente, halo do sol e nuvens suaves.

uniform vec3 top_color : source_color = vec3(0.16, 0.44, 0.86);
uniform vec3 horizon_color : source_color = vec3(0.72, 0.86, 0.96);
uniform vec3 ground_color : source_color = vec3(0.52, 0.58, 0.64);
uniform vec3 sun_color : source_color = vec3(1.0, 0.93, 0.78);
uniform vec3 sun_dir = vec3(0.4, 0.55, 0.6);
uniform float sun_size = 0.9994;
uniform float cloud_amount : hint_range(0.0, 1.0) = 0.35;
uniform float cloud_scale = 3.0;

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
	col += sun_color * smoothstep(sun_size, 1.0, s) * 1.2;
	col += sun_color * pow(s, 28.0) * 0.35;
	// Nuvens em plano projetado, apenas acima do horizonte.
	if (h > 0.02) {
		vec2 uv = EYEDIR.xz / (h + 0.18) * cloud_scale;
		float n = noise(uv) * 0.6 + noise(uv * 2.1) * 0.3 + noise(uv * 4.3) * 0.1;
		float clouds = smoothstep(0.55, 0.85, n) * cloud_amount * smoothstep(0.02, 0.25, h);
		col = mix(col, vec3(0.95, 0.96, 1.0), clouds);
	}
	COLOR = col;
}
