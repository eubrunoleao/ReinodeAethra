shader_type spatial;
// Sombrios: mantem a pele neutra/escura do corpo e colore APENAS a regiao
// de roupa intima (pixels acromaticos cinza-escuros da textura do pack).
// A textura original e usada como base; a classificacao e feita por HSV.

render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap;
uniform sampler2D roughness_tex : hint_default_white;

uniform vec3 cor_pele : source_color = vec3(0.32, 0.25, 0.45);
uniform vec3 cor_roupa : source_color = vec3(0.06, 0.08, 0.25);

// Faixa de cor considerada roupa intima: saturacao baixa e cinza medio/escuro.
uniform float roupa_sat_max : hint_range(0.0, 1.0) = 0.12;
uniform float roupa_val_min : hint_range(0.0, 1.0) = 0.08;
uniform float roupa_val_max : hint_range(0.0, 1.0) = 0.45;

vec3 rgb_para_hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	float e = 1.0e-10;
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

void fragment() {
	vec4 tex = texture(albedo_tex, UV);
	vec3 hsv = rgb_para_hsv(tex.rgb);

	float roupa = (1.0 - step(roupa_sat_max, hsv.y))
		* step(roupa_val_min, hsv.z)
		* (1.0 - step(roupa_val_max, hsv.z));

	ALBEDO = mix(tex.rgb * cor_pele, cor_roupa, roupa);
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = 1.0;
	ROUGHNESS = texture(roughness_tex, UV).g;
	METALLIC = 0.0;
	SPECULAR = 0.3;
}
