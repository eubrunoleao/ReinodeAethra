shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley;
// Grama e flores dinâmicas 100% na GPU (custo mínimo):
// - ondas contínuas de vento no espaço do mundo (raízes fixas, pontas balançam)
// - dobra suavemente para os lados quando o jogador/cavalo passa por perto
// - ALPHA_SCISSOR opaco (early-Z rápido, sem overdraw e sem brilho à noite!)

uniform sampler2D albedo_tex : source_color, hint_default_white, filter_linear_mipmap;
uniform vec4 albedo_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float alpha_cutoff : hint_range(0.0, 1.0) = 0.42;
uniform float wind_strength = 0.18;
uniform float wind_speed = 1.9;
uniform float height_scale = 1.2;
uniform vec3 actor_pos = vec3(0.0, -999.0, 0.0);
uniform float bend_radius = 2.4;
uniform float bend_strength = 0.65;

void vertex() {
	// Peso vertical: 0 na base (raiz presa no chão), cresce suavemente até as pontas.
	float w = clamp(VERTEX.y / max(height_scale, 0.15), 0.0, 1.5);
	w = w * w;
	vec3 world_origin = MODEL_MATRIX[3].xyz;
	vec3 world_v = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;

	// Duas ondas de vento viajando pelo continente.
	float gust = sin(world_origin.x * 0.14 + world_origin.z * 0.11 + TIME * wind_speed)
			+ 0.45 * cos(world_origin.x * 0.31 - world_origin.z * 0.27 + TIME * wind_speed * 1.65);
	vec3 world_disp = vec3(gust * wind_strength * w, -abs(gust) * wind_strength * 0.14 * w, gust * wind_strength * 0.6 * w);

	// Dobra interativa ao redor do jogador / cavalo / carroça.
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

	// Converte o deslocamento de mundo para o espaço local da instância (MultiMesh compatível).
	mat3 inv_rot = transpose(mat3(MODEL_MATRIX));
	float sx = max(length(MODEL_MATRIX[0].xyz), 0.001);
	float sy = max(length(MODEL_MATRIX[1].xyz), 0.001);
	float sz = max(length(MODEL_MATRIX[2].xyz), 0.001);
	vec3 local_disp = inv_rot * world_disp;
	VERTEX += vec3(local_disp.x / (sx * sx), local_disp.y / (sy * sy), local_disp.z / (sz * sz));
}

void fragment() {
	vec4 tex = texture(albedo_tex, UV) * albedo_tint;
	ALBEDO = tex.rgb;
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cutoff;
	ROUGHNESS = 0.90;
	METALLIC = 0.0;
	SPECULAR = 0.06;
}
