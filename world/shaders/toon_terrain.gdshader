shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// Terreno hand-painted com soft cel shading e bandas suaves.

uniform vec3 tint : source_color = vec3(1.0);
uniform float bands : hint_range(2.0, 5.0) = 3.0;
uniform float softness : hint_range(0.0, 0.5) = 0.12;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.88;
uniform sampler2D detail_tex : hint_default_white, filter_linear_mipmap;
uniform float detail_strength : hint_range(0.0, 1.0) = 0.0;
uniform float saturation_boost : hint_range(0.5, 2.0) = 1.32;

varying vec3 v_color;

void vertex() {
	v_color = COLOR.rgb;
}

void fragment() {
	float detail = texture(detail_tex, UV * 0.06).r;
	vec3 base = v_color * tint;
	float lum = dot(base, vec3(0.299, 0.587, 0.114));
	base = mix(vec3(lum), base, saturation_boost);
	ALBEDO = base * mix(1.0, 0.82 + detail * 0.36, detail_strength);
	ROUGHNESS = roughness_value;
	SPECULAR = 0.12;
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float banded = floor(ndl * bands) / max(bands - 1.0, 1.0);
	banded = clamp(banded, 0.0, 1.0);
	banded = mix(banded, ndl, softness);
	DIFFUSE_LIGHT += banded * ATTENUATION * LIGHT_COLOR / PI;
}
