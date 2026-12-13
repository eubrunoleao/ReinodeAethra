shader_type spatial;
render_mode blend_mix, cull_back, unshaded, shadows_disabled;
// Rio de magma dracônico: emissão animada com crosta escura.

uniform vec3 hot_color : source_color = vec3(1.0, 0.52, 0.12);
uniform vec3 core_color : source_color = vec3(1.0, 0.85, 0.45);
uniform vec3 crust_color : source_color = vec3(0.16, 0.07, 0.05);
uniform float flow_speed = 0.35;

varying vec2 v_uv;

void vertex() {
	v_uv = UV;
}

void fragment() {
	float flow = TIME * flow_speed;
	vec2 uv = v_uv * vec2(3.0, 8.0) + vec2(0.0, -flow);
	float n = sin(uv.x * 3.1 + sin(uv.y * 2.3)) * 0.5 + 0.5;
	float n2 = sin(uv.y * 5.0 + flow * 2.0 + n * 3.0) * 0.5 + 0.5;
	float heat = clamp(n * 0.6 + n2 * 0.6, 0.0, 1.0);
	vec3 col = mix(crust_color, hot_color, smoothstep(0.25, 0.65, heat));
	col = mix(col, core_color, smoothstep(0.7, 0.95, heat));
	ALBEDO = col;
	EMISSION = col * (0.8 + heat * 1.6);
}
