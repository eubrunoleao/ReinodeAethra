shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// Terreno hand-painted estilizado com mapeamento triplanar em encostas:
// - Projeção triplanar em falésias, cânions e montanhas (zero estiramento vertical)
// - Micro-relevo procedural na normal (com fade à distância para evitar ruído)
// - Materiais diferenciados via UV/UV2: estrada compactada, neve alpina, margens úmidas e brasas vulcânicas
// - Cel shading suave com sombras frias e luz quente

uniform vec3 tint : source_color = vec3(1.0);
uniform float bands : hint_range(2.0, 5.0) = 3.0;
uniform float softness : hint_range(0.0, 0.5) = 0.30;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.88;
uniform sampler2D detail_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float detail_strength : hint_range(0.0, 1.0) = 0.52;
uniform float saturation_boost : hint_range(0.5, 2.0) = 1.24;
uniform float bump_strength : hint_range(0.0, 0.6) = 0.24;
uniform vec3 season_tint = vec3(1.0);
uniform float season_snow : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_color;
varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying vec4 v_masks; // x=road, y=snow, z=wet, w=ember

float sample_triplanar(vec3 wp, vec3 tw, float sc) {
	float sx = texture(detail_tex, wp.zy * sc).r;
	float sy = texture(detail_tex, wp.xz * sc).r;
	float sz = texture(detail_tex, wp.xy * sc).r;
	return sx * tw.x + sy * tw.y + sz * tw.z;
}

void vertex() {
	v_color = COLOR.rgb;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_masks = vec4(UV.x, UV.y, UV2.x, UV2.y);
}

void fragment() {
	vec3 wn = normalize(v_world_normal);
	float steep = smoothstep(0.24, 0.62, 1.0 - clamp(wn.y, 0.0, 1.0));
	float road = clamp(v_masks.x, 0.0, 1.0);
	float snow = clamp(v_masks.y, 0.0, 1.0);
	float wet = clamp(max(v_masks.z, 1.0 - smoothstep(0.0, 1.8, v_world_pos.y)), 0.0, 1.0);
	float ember = clamp(v_masks.w, 0.0, 1.0);

	// Três escalas orgânicas de pincelada no espaço do mundo.
	float d_broad = texture(detail_tex, v_world_pos.xz * 0.0045).r;
	float d_macro = texture(detail_tex, v_world_pos.xz * 0.022 + vec2(0.37, 0.19)).r;
	float d_micro = texture(detail_tex, v_world_pos.xz * 0.135 - vec2(0.11, 0.43)).r;

	// Projeção triplanar automática nas paredes íngremes (cânions, Monte Eldros, vulcão).
	if (steep > 0.02) {
		vec3 tw = pow(abs(wn), vec3(4.0));
		tw /= max(tw.x + tw.y + tw.z, 0.0001);
		float tri_macro = sample_triplanar(v_world_pos + vec3(11.3, 4.7, 7.1), tw, 0.028);
		float tri_micro = sample_triplanar(v_world_pos - vec3(3.1, 8.9, 5.4), tw, 0.15);
		d_macro = mix(d_macro, tri_macro, steep);
		d_micro = mix(d_micro, tri_micro, steep);
	}

	float detail = d_broad * 0.40 + d_macro * 0.36 + d_micro * 0.24;

	// Cobertura sazonal (neve nas planícies no inverno, preservando terras vulcânicas dracônicas e encostas verticais).
	float draco_heat = 1.0 - smoothstep(1250.0, 1850.0, length(v_world_pos.xz - vec2(2900.0, 1900.0)));
	float winter_patch = smoothstep(0.18, 0.64, d_broad * 0.55 + d_macro * 0.45 + season_snow * 0.36);
	float winter_snow = season_snow * (1.0 - steep * 0.82) * (1.0 - ember) * (1.0 - draco_heat * 0.92)
			* smoothstep(0.5, 4.2, v_world_pos.y) * winter_patch;
	snow = max(snow, winter_snow);

	// Variação cromática quente/fria nas manchas de solo (reduzida em estradas e neve).
	vec3 warm_shift = vec3(1.07, 1.04, 0.91);
	vec3 cool_shift = vec3(0.87, 0.94, 0.99);
	vec3 patch_tint = mix(cool_shift, warm_shift, smoothstep(0.28, 0.72, d_broad));
	patch_tint = mix(patch_tint, vec3(1.0), clamp(road * 0.72 + snow * 0.65, 0.0, 1.0));

	// Estrias geológicas e fissuras esculpidas em encostas, cânions e falésias.
	float strata = sin(v_world_pos.y * 1.05 + d_macro * 4.8) * 0.5 + 0.5;
	float crevice = smoothstep(0.18, 0.55, d_micro);
	float rock_shade = mix(1.0, (0.68 + strata * 0.34) * (0.86 + crevice * 0.20), steep);

	// Cascalho fino e bordas orgânicas nas estradas continentais.
	float road_grain = mix(1.0, 0.86 + d_micro * 0.28, road);

	// Micro-relevo procedural na normal (com atenuação suave à distância).
	float cam_dist = length(VERTEX);
	float bump_fade = 1.0 - smoothstep(42.0, 130.0, cam_dist);
	if (bump_fade > 0.01 && bump_strength > 0.001) {
		float eps = 0.55;
		float h_c = d_micro;
		float h_x = texture(detail_tex, (v_world_pos.xz + vec2(eps, 0.0)) * 0.135 - vec2(0.11, 0.43)).r;
		float h_z = texture(detail_tex, (v_world_pos.xz + vec2(0.0, eps)) * 0.135 - vec2(0.11, 0.43)).r;
		float strata_dy = cos(v_world_pos.y * 1.05 + d_macro * 4.8) * 0.35 * steep;
		float amp = bump_strength * mix(0.65, 1.35, steep) * (1.0 - snow * 0.60) * bump_fade;
		vec3 world_bump = vec3((h_c - h_x) * amp, strata_dy * amp, (h_c - h_z) * amp);
		vec3 view_bump = (VIEW_MATRIX * vec4(world_bump, 0.0)).xyz;
		NORMAL = normalize(NORMAL + view_bump);
	}

	vec3 base = v_color * tint * patch_tint;
	vec3 eff_season = mix(vec3(1.0), season_tint, (1.0 - road * 0.65) * (1.0 - snow * 0.80) * (1.0 - draco_heat * 0.85));
	base *= eff_season;
	float lum = dot(base, vec3(0.299, 0.587, 0.114));
	base = mix(vec3(lum), base, mix(saturation_boost, 1.05, snow * 0.8));
	base *= mix(1.0, 0.74 + detail * 0.52, detail_strength) * rock_shade * road_grain;
	base = mix(base, vec3(0.89, 0.93, 0.98) * (0.86 + detail * 0.22), winter_snow * (1.0 - road * 0.52) * 0.88);
	base = mix(base, base * 0.68, wet * 0.58);

	// Brilho sutil das fissuras vulcânicas perto do Vulcão de Ragnar.
	if (ember > 0.02) {
		float pulse = 0.78 + 0.22 * sin(TIME * 2.4 + d_broad * 9.0);
		float glow_mask = ember * smoothstep(0.32, 0.78, d_micro + 0.25);
		EMISSION = vec3(1.0, 0.34, 0.06) * glow_mask * pulse * 1.25;
	}

	ALBEDO = clamp(base, vec3(0.0), vec3(1.0));
	float rough = roughness_value;
	rough = mix(rough, 0.80, road * 0.7);
	rough = mix(rough, 0.56, snow * 0.85);
	rough = mix(rough, 0.34, wet * 0.75);
	ROUGHNESS = rough;

	float spec = 0.10;
	spec = mix(spec, 0.24, snow * 0.85);
	spec = mix(spec, 0.42, wet * 0.80);
	SPECULAR = spec;
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float banded = floor(ndl * bands + 0.12) / max(bands - 1.0, 1.0);
	banded = clamp(banded, 0.0, 1.0);
	banded = mix(banded, ndl, softness);
	// Sombras frias (azuladas na neve) e áreas iluminadas levemente quentes.
	vec3 shadow_col = mix(vec3(0.86, 0.90, 1.04), vec3(0.78, 0.88, 1.08), clamp(max(v_masks.y, season_snow * 0.75), 0.0, 1.0));
	vec3 lit_tint = mix(shadow_col, vec3(1.04, 1.01, 0.95), banded);
	DIFFUSE_LIGHT += banded * ATTENUATION * LIGHT_COLOR * lit_tint / PI;
}
