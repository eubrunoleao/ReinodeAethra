shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley;
// Vegetação dinâmica 100% na GPU (grama, flores, arbustos e copas de árvores):
// - Ondas contínuas de vento no espaço do mundo (raízes fixas, pontas/copas balançam)
// - Tremulação sutil opcional nas folhas (flutter_strength)
// - Dobra interativa suave ao redor do jogador/cavalo (quando bend_strength > 0)
// - Variação orgânica de cor por instância, AO vertical na base e translucidez solar (BACKLIGHT)
// - ALPHA_SCISSOR opaco (early-Z rápido, sem overdraw e sem brilho à noite)

uniform sampler2D albedo_tex : source_color, hint_default_white, filter_linear_mipmap;
uniform vec4 albedo_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float alpha_cutoff : hint_range(0.0, 1.0) = 0.42;
uniform float wind_strength = 0.18;
uniform float wind_speed = 1.9;
uniform float flutter_strength = 0.0;
uniform float height_scale = 1.2;
uniform vec3 actor_pos = vec3(0.0, -999.0, 0.0);
uniform float bend_radius = 2.4;
uniform float bend_strength = 0.65;
uniform float use_vertex_color = 0.0;
uniform vec3 season_tint = vec3(1.0);
uniform float season_snow : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_vcol;
varying float v_top_mask;
varying vec3 v_world_p;
varying float v_var;

float inst_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	v_vcol = COLOR.rgb;
	v_top_mask = clamp(VERTEX.y / max(height_scale, 0.20), 0.0, 1.0);
	// Peso vertical: 0 na base/raiz (imóvel), cresce suavemente até as pontas/copa.
	float w = clamp(VERTEX.y / max(height_scale, 0.15), 0.0, 1.15);
	w = w * w;
	vec3 world_origin = MODEL_MATRIX[3].xyz;
	v_var = inst_hash(floor(world_origin.xz * 0.5));
	vec3 world_v = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_p = world_v;

	// Duas ondas continentais de vento viajando pelo terreno.
	float gust = sin(world_origin.x * 0.12 + world_origin.z * 0.09 + TIME * wind_speed)
			+ 0.45 * cos(world_origin.x * 0.29 - world_origin.z * 0.24 + TIME * wind_speed * 1.65);
	vec3 world_disp = vec3(gust * wind_strength * w, -abs(gust) * wind_strength * 0.12 * w, gust * wind_strength * 0.62 * w);

	// Tremulação delicada de alta frequência nas folhas de árvores e arbustos.
	if (flutter_strength > 0.001 && w > 0.02) {
		float fl = sin(world_v.x * 3.1 + world_v.y * 2.4 + world_v.z * 2.9 + TIME * (wind_speed * 2.6));
		float fl2 = cos(world_v.z * 3.7 - world_v.x * 2.5 + TIME * (wind_speed * 2.1));
		world_disp.x += fl * flutter_strength * w;
		world_disp.y += fl2 * flutter_strength * 0.55 * w;
		world_disp.z += fl2 * flutter_strength * w;
	}

	// Dobra interativa ao redor do jogador / cavalo / carroça (pula em árvores).
	if (bend_strength > 0.001) {
		vec3 diff = world_v - actor_pos;
		float dist_y = abs(diff.y);
		float dist_xz = length(diff.xz);
		if (dist_xz < bend_radius && dist_xz > 0.01 && dist_y < 2.8) {
			float push = (1.0 - dist_xz / bend_radius);
			push = push * push * bend_strength * w;
			vec2 away = diff.xz / dist_xz;
			world_disp.x += away.x * push;
			world_disp.z += away.y * push;
			world_disp.y -= push * 0.38;
		}
	}

	// Converte deslocamento de mundo para espaço local da instância (MultiMesh compatível).
	mat3 inv_rot = transpose(mat3(MODEL_MATRIX));
	float sx = max(length(MODEL_MATRIX[0].xyz), 0.001);
	float sy = max(length(MODEL_MATRIX[1].xyz), 0.001);
	float sz = max(length(MODEL_MATRIX[2].xyz), 0.001);
	vec3 local_disp = inv_rot * world_disp;
	VERTEX += vec3(local_disp.x / (sx * sx), local_disp.y / (sy * sy), local_disp.z / (sz * sz));
}

void fragment() {
	vec4 tex = texture(albedo_tex, UV) * albedo_tint;
	vec3 col = tex.rgb * mix(vec3(1.0), v_vcol, use_vertex_color);

	// Variação orgânica sutil por árvore/moita (evita aspecto repetitivo).
	vec3 var_tint = mix(vec3(0.92, 0.96, 1.02), vec3(1.07, 1.03, 0.91), v_var);
	col *= var_tint;

	float draco_heat = 1.0 - smoothstep(1250.0, 1850.0, length(v_world_p.xz - vec2(2900.0, 1900.0)));
	float leaf_mask = clamp(smoothstep(0.16, 0.56, v_top_mask) + smoothstep(0.01, 0.12, col.g - col.b), 0.0, 1.0);
	col *= mix(vec3(1.0), season_tint, leaf_mask * (1.0 - draco_heat * 0.85));

	// Sombra suave na base/interior + brilho natural nas pontas ao sol (integra grama ao terreno).
	float vertical_ao = mix(0.68, 1.08, smoothstep(0.0, 0.85, v_top_mask));
	col *= vertical_ao;

	float frost = season_snow * smoothstep(0.24, 0.82, v_top_mask) * (1.0 - draco_heat * 0.92) * 0.68;
	col = mix(col, vec3(0.90, 0.94, 0.98), frost);

	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cutoff;
	AO = mix(0.62, 1.0, smoothstep(0.0, 0.85, v_top_mask));
	AO_LIGHT_AFFECT = 0.45;
	ROUGHNESS = mix(0.82, 0.52, frost);
	METALLIC = 0.0;
	SPECULAR = mix(0.10, 0.28, frost);
	// Dispersão subsuperficial (translucidez solar dourada atravessando folhas e pétalas).
	BACKLIGHT = col * vec3(0.52, 0.62, 0.26) * leaf_mask * (1.0 - frost * 0.60);
}
