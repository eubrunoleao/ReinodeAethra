shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// Terreno hand-painted rico e estilizado (sem custo extra de draw calls):
// - 3 escalas de variação orgânica (manchas ensolaradas, solo úmido, micro-textura)
// - estrias rochosas marcantes em encostas e montanhas
// - sombra estilizada com leve matiz frio (azul/violeta) e luz quente (dourada)

uniform vec3 tint : source_color = vec3(1.0);
uniform float bands : hint_range(2.0, 5.0) = 3.0;
uniform float softness : hint_range(0.0, 0.5) = 0.30;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.88;
uniform sampler2D detail_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float detail_strength : hint_range(0.0, 1.0) = 0.52;
uniform float saturation_boost : hint_range(0.5, 2.0) = 1.28;

varying vec3 v_color;
varying vec3 v_world_pos;
varying vec3 v_world_normal;

void vertex() {
	v_color = COLOR.rgb;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// Três escalas orgânicas de pincelada no espaço do mundo (campo, moita, grão de grama).
	float d_broad = texture(detail_tex, v_world_pos.xz * 0.0045).r;
	float d_macro = texture(detail_tex, v_world_pos.xz * 0.022 + vec2(0.37, 0.19)).r;
	float d_micro = texture(detail_tex, v_world_pos.xz * 0.135 - vec2(0.11, 0.43)).r;
	float detail = d_broad * 0.42 + d_macro * 0.36 + d_micro * 0.22;

	// Variação cromática quente/fria nas manchas do chão (quebra a aparência neutra/chapada).
	vec3 warm_shift = vec3(1.08, 1.05, 0.90);
	vec3 cool_shift = vec3(0.86, 0.94, 0.98);
	vec3 patch_tint = mix(cool_shift, warm_shift, smoothstep(0.28, 0.72, d_broad));

	// Estrias rochosas nítidas em encostas, cânions e falésias.
	float steep = smoothstep(0.26, 0.65, 1.0 - clamp(v_world_normal.y, 0.0, 1.0));
	float strata = sin(v_world_pos.y * 1.15 + d_macro * 4.5) * 0.5 + 0.5;
	float rock_shade = mix(1.0, 0.72 + strata * 0.36, steep);

	// Margem úmida próxima ao nível da água.
	float wet = 1.0 - smoothstep(0.0, 1.8, v_world_pos.y);

	vec3 base = v_color * tint * patch_tint;
	float lum = dot(base, vec3(0.299, 0.587, 0.114));
	base = mix(vec3(lum), base, saturation_boost);
	base *= mix(1.0, 0.72 + detail * 0.56, detail_strength) * rock_shade;
	base = mix(base, base * 0.72, wet * 0.55);

	ALBEDO = clamp(base, vec3(0.0), vec3(1.0));
	ROUGHNESS = mix(roughness_value, 0.42, wet * 0.65);
	SPECULAR = mix(0.10, 0.35, wet);
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float banded = floor(ndl * bands + 0.12) / max(bands - 1.0, 1.0);
	banded = clamp(banded, 0.0, 1.0);
	banded = mix(banded, ndl, softness);
	// Leve nuance quente nas áreas iluminadas e sombra mais rica.
	vec3 lit_tint = mix(vec3(0.86, 0.90, 1.04), vec3(1.04, 1.01, 0.95), banded);
	DIFFUSE_LIGHT += banded * ATTENUATION * LIGHT_COLOR * lit_tint / PI;
}
