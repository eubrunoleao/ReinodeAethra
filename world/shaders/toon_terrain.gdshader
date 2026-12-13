shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// Terreno hand-painted otimizado: soft cel shading, detalhe em duas escalas,
// estrias rochosas em encostas íngremes e areia úmida próxima à linha d'água.

uniform vec3 tint : source_color = vec3(1.0);
uniform float bands : hint_range(2.0, 5.0) = 3.0;
uniform float softness : hint_range(0.0, 0.5) = 0.28;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.88;
uniform sampler2D detail_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float detail_strength : hint_range(0.0, 1.0) = 0.36;
uniform float saturation_boost : hint_range(0.5, 2.0) = 1.12;

varying vec3 v_color;
varying vec3 v_world_pos;
varying vec3 v_world_normal;

void vertex() {
	v_color = COLOR.rgb;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// Detalhe de pincelada em duas escalas (macro + micro) no espaço do mundo.
	float d_macro = texture(detail_tex, v_world_pos.xz * 0.014).r;
	float d_micro = texture(detail_tex, v_world_pos.xz * 0.095).r;
	float detail = d_macro * 0.65 + d_micro * 0.35;

	// Estrias horizontais sutis de rocha em encostas e falésias íngremes.
	float steep = smoothstep(0.28, 0.68, 1.0 - clamp(v_world_normal.y, 0.0, 1.0));
	float strata = sin(v_world_pos.y * 0.95 + d_macro * 4.0) * 0.5 + 0.5;
	float rock_shade = mix(1.0, 0.78 + strata * 0.32, steep);

	// Areia/terra úmida próxima ao nível do mar.
	float wet = 1.0 - smoothstep(0.0, 1.8, v_world_pos.y);

	vec3 base = v_color * tint;
	float lum = dot(base, vec3(0.299, 0.587, 0.114));
	base = mix(vec3(lum), base, saturation_boost);
	base *= mix(1.0, 0.78 + detail * 0.44, detail_strength) * rock_shade;
	base = mix(base, base * 0.72, wet * 0.55);

	ALBEDO = base;
	ROUGHNESS = mix(roughness_value, 0.42, wet * 0.65);
	SPECULAR = mix(0.12, 0.35, wet);
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float banded = floor(ndl * bands + 0.12) / max(bands - 1.0, 1.0);
	banded = clamp(banded, 0.0, 1.0);
	banded = mix(banded, ndl, softness);
	DIFFUSE_LIGHT += banded * ATTENUATION * LIGHT_COLOR / PI;
}
