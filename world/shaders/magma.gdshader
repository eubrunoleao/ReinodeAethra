shader_type spatial;
render_mode blend_mix, cull_back, unshaded, shadows_disabled;
// Rio de magma dracônico: fluxo contínuo ao longo da spline (UV.y), com bordas
// mais resfriadas (UV.x perto de 0 e 1) e núcleo incandescente.

uniform vec3 hot_color : source_color = vec3(1.0, 0.50, 0.10);
uniform vec3 core_color : source_color = vec3(1.0, 0.88, 0.45);
uniform vec3 crust_color : source_color = vec3(0.14, 0.06, 0.04);
uniform float flow_speed = 0.45;

varying vec2 v_uv;

void vertex() {
	v_uv = UV;
}

void fragment() {
	float flow = TIME * flow_speed;
	vec2 uv = vec2(v_uv.x * 3.5, v_uv.y * 2.5 - flow);
	float n = sin(uv.x * 3.1 + sin(uv.y * 2.3)) * 0.5 + 0.5;
	float n2 = sin(uv.y * 5.2 - flow * 1.4 + n * 2.8) * 0.5 + 0.5;
	// Centro do rio (UV.x = 0.5) é mais quente que as margens (0 e 1).
	float center_heat = 1.0 - pow(abs(v_uv.x * 2.0 - 1.0), 2.2);
	float heat = clamp((n * 0.55 + n2 * 0.55) * (0.45 + 0.65 * center_heat), 0.0, 1.0);
	vec3 col = mix(crust_color, hot_color, smoothstep(0.22, 0.62, heat));
	col = mix(col, core_color, smoothstep(0.68, 0.94, heat));
	ALBEDO = col;
	EMISSION = col * (0.9 + heat * 1.8);
}
