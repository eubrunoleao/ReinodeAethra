shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley;
// Cortina animada de cachoeira 3D estilizada:
// - Fluxo vertical rápido em múltiplas camadas de espuma e faixas turquesa
// - Crista espumante no topo e rebentação branca intensa na base
// - Ondulação orgânica sutil nos vértices da cortina

uniform vec3 water_color : source_color = vec3(0.24, 0.72, 0.88);
uniform vec3 foam_color : source_color = vec3(0.92, 0.98, 1.0);
uniform float flow_speed = 1.65;
uniform float alpha_base : hint_range(0.2, 1.0) = 0.84;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	float t = TIME * flow_speed;
	float ripple = sin(UV.x * 16.0 + t * 2.2) * cos(UV.y * 9.0 - t * 3.8);
	float edge_damp = sin(clamp(UV.x, 0.0, 1.0) * PI);
	VERTEX += NORMAL * ripple * 0.18 * edge_damp;
}

void fragment() {
	float t = TIME * flow_speed;
	// Duas camadas de listras verticais descendo em velocidades diferentes.
	float n1 = vnoise(vec2(UV.x * 11.0, UV.y * 5.0 - t * 2.2));
	float n2 = vnoise(vec2(UV.x * 22.0 + 3.1, UV.y * 9.0 - t * 3.4));
	float streaks = smoothstep(0.36, 0.78, n1 * 0.62 + n2 * 0.38);

	// Espuma densa no topo (crista da queda) e na base (impacto na piscina).
	float top_foam = 1.0 - smoothstep(0.0, 0.16, UV.y);
	float bot_foam = smoothstep(0.74, 0.98, UV.y);
	float foam = clamp(streaks * 0.72 + top_foam * 0.85 + bot_foam * 0.95, 0.0, 1.0);

	// Suaviza bordas laterais para encaixar naturalmente nos rochedos.
	float side_fade = smoothstep(0.0, 0.12, UV.x) * (1.0 - smoothstep(0.88, 1.0, UV.x));

	vec3 col = mix(water_color, foam_color, foam);
	ALBEDO = col;
	ALPHA = clamp((alpha_base + foam * 0.16) * side_fade, 0.0, 1.0);
	ROUGHNESS = mix(0.18, 0.55, foam);
	SPECULAR = 0.55;
	EMISSION = foam_color * (foam * 0.12);
}
