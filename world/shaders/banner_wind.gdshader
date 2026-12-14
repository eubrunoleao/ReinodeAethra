shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley;
// Estandartes e bandeiras heráldicas ao vento (100% na GPU):
// - Topo preso na haste (UV.y = 0), cauda ondula livremente no vento (UV.y = 1)
// - Faixa heráldica central e recorte em flâmula na ponta inferior

uniform vec3 primary_color : source_color = vec3(0.16, 0.34, 0.68);
uniform vec3 accent_color : source_color = vec3(0.92, 0.78, 0.36);
uniform float wind_strength = 0.24;
uniform float wind_speed = 2.6;

varying vec2 v_uv;

void vertex() {
	v_uv = UV;
	float hang = clamp(UV.y, 0.0, 1.0);
	float sway = hang * hang;
	vec3 orig = MODEL_MATRIX[3].xyz;
	float phase = orig.x * 0.19 + orig.z * 0.13;
	float w1 = sin(hang * 5.2 - TIME * wind_speed + phase);
	float w2 = cos(UV.x * 4.5 + hang * 3.1 - TIME * (wind_speed * 1.45) + phase);
	VERTEX.z += (w1 * 0.72 + w2 * 0.28) * wind_strength * sway;
	VERTEX.x += sin(hang * 2.8 - TIME * (wind_speed * 0.75) + phase) * wind_strength * 0.28 * sway;
}

void fragment() {
	// Recorte heráldico em ponta de flâmula (V invertido) nos últimos 18% do tecido.
	float tip = (v_uv.y - 0.82) / 0.18;
	if (tip > 0.0) {
		float edge_dist = abs(v_uv.x - 0.5) * 2.0;
		if (edge_dist < tip * 0.75) {
			discard;
		}
	}
	// Borda dourada lateral + faixa heráldica central + losango/emblema no peito.
	float border = step(0.86, abs(v_uv.x - 0.5) * 2.0);
	float stripe = 1.0 - smoothstep(0.08, 0.13, abs(v_uv.x - 0.5));
	vec2 d_center = abs(v_uv - vec2(0.5, 0.40));
	float crest = 1.0 - smoothstep(0.16, 0.19, d_center.x * 1.4 + d_center.y * 0.9);
	float trim = clamp(max(max(border, stripe * 0.55), crest), 0.0, 1.0);
	// Dobra sutil de tecido para volume estilizado.
	float fold = 0.90 + 0.10 * sin(v_uv.y * 14.0 + v_uv.x * 6.0);
	ALBEDO = mix(primary_color, accent_color, trim) * fold;
	ROUGHNESS = 0.86;
	SPECULAR = 0.08;
}
