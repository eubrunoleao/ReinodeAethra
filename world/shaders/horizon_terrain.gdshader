shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley;
// Horizonte macro do continente (1 draw call):
// Exibe montanhas distantes (Monte Eldros, Vulcão de Ragnar, cordilheiras e ilhas)
// além da distância de streaming dos chunks, com variação orgânica de pinceladas
// e transição harmoniosa para os TerrainChunks detalhados.

uniform vec3 viewer_pos = vec3(0.0);
uniform float cutout_radius = 900.0;
uniform float blend_band = 200.0;
uniform float bands : hint_range(2.0, 6.0) = 4.0;
uniform float softness : hint_range(0.0, 1.0) = 0.48;
uniform float saturation_boost : hint_range(0.5, 2.0) = 1.15;
uniform vec3 season_tint = vec3(1.0);
uniform float season_snow : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_color;
varying vec3 v_world_pos;
varying float v_ember;
varying float v_snow;

float h_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float h_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(h_hash(i), h_hash(i + vec2(1.0, 0.0)), f.x),
		mix(h_hash(i + vec2(0.0, 1.0)), h_hash(i + vec2(1.0, 1.0)), f.x),
		f.y);
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float dist = length(wp.xz - viewer_pos.xz);
	float sink = (1.0 - smoothstep(cutout_radius, cutout_radius + blend_band, dist)) * 7.5;
	VERTEX.y -= sink;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_color = COLOR.rgb;
	v_ember = UV.x;
	v_snow = UV.y;
}

void fragment() {
	float dist = length(v_world_pos.xz - viewer_pos.xz);
	if (dist < cutout_radius) {
		discard;
	}
	float macro_n = h_noise(v_world_pos.xz * 0.0045) * 0.65 + h_noise(v_world_pos.xz * 0.014) * 0.35;
	float draco_heat = 1.0 - smoothstep(1250.0, 1850.0, length(v_world_pos.xz - vec2(2900.0, 1900.0)));
	float w_snow = season_snow * (1.0 - v_ember) * (1.0 - draco_heat * 0.92) * smoothstep(1.0, 6.0, v_world_pos.y);
	float eff_snow = max(v_snow, w_snow);
	vec3 base = v_color * mix(vec3(1.0), season_tint, (1.0 - eff_snow * 0.80) * (1.0 - draco_heat * 0.85));
	float lum = dot(base, vec3(0.299, 0.587, 0.114));
	base = mix(vec3(lum), base, mix(saturation_boost, 1.04, eff_snow));
	base *= (0.82 + macro_n * 0.34);
	base = mix(base, vec3(0.87, 0.92, 0.98) * (0.90 + macro_n * 0.16), w_snow * 0.84);
	ALBEDO = clamp(base, vec3(0.0), vec3(1.0));
	ROUGHNESS = mix(0.90, 0.54, eff_snow);
	SPECULAR = mix(0.10, 0.26, eff_snow);
	if (v_ember > 0.04) {
		float pulse = 0.80 + 0.20 * sin(TIME * 2.0);
		EMISSION = vec3(1.0, 0.36, 0.08) * v_ember * pulse * 1.55;
	}
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float banded = floor(ndl * bands + 0.15) / max(bands - 1.0, 1.0);
	banded = clamp(banded, 0.0, 1.0);
	banded = mix(banded, ndl, softness);
	vec3 shadow_col = mix(vec3(0.76, 0.84, 1.05), vec3(0.72, 0.85, 1.12), v_snow);
	vec3 lit_tint = mix(shadow_col, vec3(1.05, 1.02, 0.94), banded);
	DIFFUSE_LIGHT += banded * ATTENUATION * LIGHT_COLOR * lit_tint / PI;
}
