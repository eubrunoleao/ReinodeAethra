shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// Terreno hand-painted PBR de alta fidelidade:
// - Ruído procedural multi-escala (FBM + Voronoi celular) quebrando qualquer repetição no mapa
// - Mapas de normais e rugosidade procedurais + mapas PBR reais (rocha ORM/Normal e estrada Normal/Roughness)
// - Oclusão de ambiente (AO) de fendas, rochas, cavidades de solo e bordas de estrada
// - Iluminação estilizada com sombras frias, luz solar quente, rim light e brilho úmido/neve

uniform vec3 tint : source_color = vec3(1.0);
uniform float bands : hint_range(2.0, 6.0) = 4.0;
uniform float softness : hint_range(0.0, 1.0) = 0.52;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.86;
uniform sampler2D detail_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D terrain_normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D terrain_roughness_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_albedo_tex : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_orm_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D road_albedo_tex : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D road_normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D road_roughness_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float detail_strength : hint_range(0.0, 1.0) = 0.58;
uniform float procedural_noise_strength : hint_range(0.0, 1.0) = 0.62;
uniform float ao_strength : hint_range(0.0, 1.0) = 0.72;
uniform float saturation_boost : hint_range(0.5, 2.0) = 1.16;
uniform float bump_strength : hint_range(0.0, 0.8) = 0.40;
uniform vec3 season_tint = vec3(1.0);
uniform float season_snow : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_color;
varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying vec4 v_masks; // x=road, y=snow, z=wet, w=ember

float p_hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

vec2 p_hash2(vec2 p) {
	return vec2(p_hash(p), p_hash(p + vec2(37.1, 17.3)));
}

float p_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = p_hash(i);
	float b = p_hash(i + vec2(1.0, 0.0));
	float c = p_hash(i + vec2(0.0, 1.0));
	float d = p_hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// Ruído procedural FBM em 3 oitavas no espaço do mundo (sem repetição de ladrilhos).
float p_fbm(vec2 p) {
	float v = 0.0;
	float amp = 0.54;
	mat2 rot = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	for (int i = 0; i < 3; i++) {
		v += p_noise(p) * amp;
		p = rot * p * 2.07 + vec2(19.1, 7.3);
		amp *= 0.48;
	}
	return v;
}

// Ruído celular Voronoi rápido para micro-cascalho, tufos de terra e cavidades orgânicas.
float p_voronoi_grain(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float md = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = p_hash2(i + g);
			vec2 r = g + o - f;
			md = min(md, dot(r, r));
		}
	}
	return sqrt(md);
}

float sample_triplanar_r(sampler2D tex, vec3 wp, vec3 tw, float sc) {
	float sx = texture(tex, wp.zy * sc).r;
	float sy = texture(tex, wp.xz * sc).r;
	float sz = texture(tex, wp.xy * sc).r;
	return sx * tw.x + sy * tw.y + sz * tw.z;
}

vec3 sample_triplanar_rgb(sampler2D tex, vec3 wp, vec3 tw, float sc) {
	vec3 sx = texture(tex, wp.zy * sc).rgb;
	vec3 sy = texture(tex, wp.xz * sc).rgb;
	vec3 sz = texture(tex, wp.xy * sc).rgb;
	return sx * tw.x + sy * tw.y + sz * tw.z;
}

vec3 sample_triplanar_world_normal(sampler2D ntex, vec3 wp, vec3 wn, vec3 tw, float sc, float strength) {
	vec3 nx = texture(ntex, wp.zy * sc).xyz * 2.0 - 1.0;
	vec3 ny = texture(ntex, wp.xz * sc).xyz * 2.0 - 1.0;
	vec3 nz = texture(ntex, wp.xy * sc).xyz * 2.0 - 1.0;
	vec3 wx = vec3(0.0, nx.y, nx.x) * strength;
	vec3 wy = vec3(ny.x, 0.0, ny.y) * strength;
	vec3 wz = vec3(nz.x, nz.y, 0.0) * strength;
	return normalize(wn + wx * tw.x + wy * tw.y + wz * tw.z);
}

void vertex() {
	v_color = COLOR.rgb;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_masks = vec4(UV.x, UV.y, UV2.x, UV2.y);
}

void fragment() {
	vec3 wn = normalize(v_world_normal);
	float steep = smoothstep(0.18, 0.54, 1.0 - clamp(wn.y, 0.0, 1.0));
	float road = clamp(v_masks.x, 0.0, 1.0);
	float snow = clamp(v_masks.y, 0.0, 1.0);
	float wet = clamp(max(v_masks.z, 1.0 - smoothstep(0.0, 1.9, v_world_pos.y)), 0.0, 1.0);
	float ember = clamp(v_masks.w, 0.0, 1.0);

	vec3 tw = pow(abs(wn), vec3(4.0));
	tw /= max(tw.x + tw.y + tw.z, 0.0001);

	float cam_dist = length(VERTEX);
	float near_fade = 1.0 - smoothstep(45.0, 175.0, cam_dist);
	float micro_fade = 1.0 - smoothstep(18.0, 72.0, cam_dist);

	// 1. Ruído procedural multi-escala no mapa (quebra macro + meso + Voronoi micro).
	float proc_macro = p_fbm(v_world_pos.xz * 0.0075 + vec2(3.1, 8.7));
	float proc_meso  = p_fbm(v_world_pos.xz * 0.048 - vec2(11.4, 5.2));
	float proc_grain = micro_fade > 0.01 ? p_voronoi_grain(v_world_pos.xz * 0.62) : 0.52;

	// Combina textura sem emendas + ruído procedural para variação orgânica sem repetição.
	float d_broad = mix(texture(detail_tex, v_world_pos.xz * 0.0042).r, proc_macro, procedural_noise_strength * 0.68);
	float d_macro = mix(texture(detail_tex, v_world_pos.xz * 0.022 + vec2(0.37, 0.19)).r, proc_meso, procedural_noise_strength * 0.55);
	float d_micro = texture(detail_tex, v_world_pos.xz * 0.145 - vec2(0.11, 0.43)).r;
	float d_fine  = texture(detail_tex, v_world_pos.xz * 0.36 + vec2(0.61, 0.27)).r;

	// Textura PBR real de rocha + ORM (R=AO, G=Roughness) nas encostas/montanhas.
	vec3 rock_pbr = vec3(1.0);
	float rock_ao = 1.0;
	float rock_rough = 0.88;
	if (steep > 0.02) {
		float tri_macro = sample_triplanar_r(detail_tex, v_world_pos + vec3(11.3, 4.7, 7.1), tw, 0.028);
		float tri_micro = sample_triplanar_r(detail_tex, v_world_pos - vec3(3.1, 8.9, 5.4), tw, 0.15);
		d_macro = mix(d_macro, tri_macro, steep);
		d_micro = mix(d_micro, tri_micro, steep);
		vec3 rt_col = sample_triplanar_rgb(rock_albedo_tex, v_world_pos, tw, 0.16);
		vec3 rt_orm = sample_triplanar_rgb(rock_orm_tex, v_world_pos, tw, 0.16);
		float rt_lum = dot(rt_col, vec3(0.299, 0.587, 0.114));
		rock_pbr = mix(vec3(1.0), vec3(0.60 + rt_lum * 0.70) * (0.84 + rt_col * 0.32), steep * 0.88);
		rock_ao = mix(1.0, clamp(rt_orm.r, 0.35, 1.0), steep);
		rock_rough = clamp(rt_orm.g, 0.35, 0.98);
	}

	float detail = d_broad * 0.32 + d_macro * 0.32 + d_micro * 0.20 + d_fine * 0.10 + (1.0 - clamp(proc_grain, 0.0, 1.0)) * 0.06;

	// Cobertura sazonal (neve nas planícies no inverno, preservando terras vulcânicas dracônicas e paredes verticais).
	float draco_heat = 1.0 - smoothstep(1250.0, 1850.0, length(v_world_pos.xz - vec2(2900.0, 1900.0)));
	float winter_patch = smoothstep(0.18, 0.64, d_broad * 0.55 + d_macro * 0.45 + season_snow * 0.36);
	float winter_snow = season_snow * (1.0 - steep * 0.82) * (1.0 - ember) * (1.0 - draco_heat * 0.92)
			* smoothstep(0.5, 4.2, v_world_pos.y) * winter_patch;
	snow = max(snow, winter_snow);

	// Variação cromática rica de prados (manchas quentes ensolaradas vs sombras úmidas de solo).
	vec3 warm_shift = vec3(1.09, 1.05, 0.87);
	vec3 cool_shift = vec3(0.83, 0.95, 0.99);
	vec3 patch_tint = mix(cool_shift, warm_shift, smoothstep(0.22, 0.78, d_broad * 0.60 + proc_meso * 0.40));
	patch_tint = mix(patch_tint, vec3(1.0), clamp(road * 0.75 + snow * 0.70, 0.0, 1.0));

	// Estrias geológicas e fissuras esculpidas em encostas, cânions e falésias.
	float strata = sin(v_world_pos.y * 1.15 + d_macro * 5.2 + proc_macro * 2.4) * 0.5 + 0.5;
	float crevice = smoothstep(0.14, 0.56, d_micro * 0.72 + (1.0 - proc_grain) * 0.28);
	float rock_shade = mix(1.0, (0.62 + strata * 0.40) * (0.80 + crevice * 0.26), steep);

	// Estradas com textura PBR real de alvenaria/cascalho + mapa de rugosidade.
	vec3 road_mod = vec3(1.0);
	float road_rough = 0.76;
	if (road > 0.02) {
		vec3 rd_tex = texture(road_albedo_tex, v_world_pos.xz * 0.28).rgb;
		float rd_lum = dot(rd_tex, vec3(0.299, 0.587, 0.114));
		road_mod = mix(vec3(1.0), vec3(0.70 + rd_lum * 0.50) * (0.88 + d_fine * 0.24), road);
		road_rough = clamp(texture(road_roughness_tex, v_world_pos.xz * 0.28).r, 0.35, 0.96);
	}

	// 2. Mapa de Normais completo: solo procedural em 2 escalas (anti-tiling) + rocha PBR + estrada PBR + micro-relevo.
	if (near_fade > 0.01 && bump_strength > 0.001) {
		vec3 wn_mod = wn;
		// Mapa de normais do solo/grama/areia em duas escalas rotacionadas (zero repetição visível).
		vec2 uv_n1 = v_world_pos.xz * 0.11;
		vec2 uv_n2 = mat2(vec2(0.8, -0.6), vec2(0.6, 0.8)) * (v_world_pos.xz * 0.29) + vec2(0.41, 0.73);
		vec3 tn1 = texture(terrain_normal_tex, uv_n1).xyz * 2.0 - 1.0;
		vec3 tn2 = texture(terrain_normal_tex, uv_n2).xyz * 2.0 - 1.0;
		vec2 tn_xy = tn1.xy * 0.62 + tn2.xy * 0.38;
		float ground_n_str = bump_strength * (1.0 - steep * 0.65) * (1.0 - snow * 0.55) * near_fade * 0.95;
		wn_mod = normalize(wn_mod + vec3(tn_xy.x, 0.0, tn_xy.y) * ground_n_str);

		if (steep > 0.04) {
			wn_mod = sample_triplanar_world_normal(rock_normal_tex, v_world_pos, wn_mod, tw, 0.16, steep * 0.62 * near_fade);
		}
		if (road > 0.04) {
			vec3 rn = texture(road_normal_tex, v_world_pos.xz * 0.28).xyz * 2.0 - 1.0;
			wn_mod = normalize(wn_mod + vec3(rn.x, 0.0, rn.y) * (road * 0.44 * near_fade));
		}

		// Micro-relevo procedural (estrias rochosas + granulação Voronoi perto da câmera).
		float eps = 0.42;
		float h_c = d_micro * 0.62 + d_fine * 0.38;
		float h_x = texture(detail_tex, (v_world_pos.xz + vec2(eps, 0.0)) * 0.145 - vec2(0.11, 0.43)).r * 0.62
				  + texture(detail_tex, (v_world_pos.xz + vec2(eps, 0.0)) * 0.36 + vec2(0.61, 0.27)).r * 0.38;
		float h_z = texture(detail_tex, (v_world_pos.xz + vec2(0.0, eps)) * 0.145 - vec2(0.11, 0.43)).r * 0.62
				  + texture(detail_tex, (v_world_pos.xz + vec2(0.0, eps)) * 0.36 + vec2(0.61, 0.27)).r * 0.38;
		float strata_dy = cos(v_world_pos.y * 1.15 + d_macro * 5.2 + proc_macro * 2.4) * 0.45 * steep;
		float amp = bump_strength * mix(0.65, 1.38, steep) * (1.0 - snow * 0.62) * near_fade;
		vec3 world_bump = vec3((h_c - h_x) * amp, strata_dy * amp, (h_c - h_z) * amp);
		vec3 final_wn = normalize(wn_mod + world_bump);
		NORMAL = normalize((VIEW_MATRIX * vec4(final_wn, 0.0)).xyz);
	}

	vec3 base = v_color * tint * patch_tint;
	vec3 eff_season = mix(vec3(1.0), season_tint, (1.0 - road * 0.65) * (1.0 - snow * 0.80) * (1.0 - draco_heat * 0.85));
	base *= eff_season;
	float lum = dot(base, vec3(0.299, 0.587, 0.114));
	base = mix(vec3(lum), base, mix(saturation_boost, 1.05, snow * 0.8));
	base *= mix(1.0, 0.70 + detail * 0.58, detail_strength) * rock_shade * rock_pbr * road_mod;
	// Efeito sutil de micro-cascalho e tufos no close-up.
	base *= mix(1.0, 0.90 + (1.0 - clamp(proc_grain, 0.0, 1.0)) * 0.22, micro_fade * 0.45 * (1.0 - snow * 0.7));
	base = mix(base, vec3(0.88, 0.93, 0.99) * (0.86 + detail * 0.24), winter_snow * (1.0 - road * 0.52) * 0.90);
	base = mix(base, base * 0.62, wet * 0.64);

	if (ember > 0.02) {
		float pulse = 0.78 + 0.22 * sin(TIME * 2.4 + d_broad * 9.0);
		float glow_mask = ember * smoothstep(0.28, 0.74, d_micro + 0.25);
		EMISSION = vec3(1.0, 0.34, 0.06) * glow_mask * pulse * 1.55;
	}

	ALBEDO = clamp(base, vec3(0.0), vec3(1.0));

	// 3. Oclusão de Ambiente (AO) multi-camada: fendas de rocha ORM + cavidades Voronoi + dobras macro + bordas de estrada.
	float cavity_ao = mix(0.68, 1.0, clamp(crevice * 0.72 + (1.0 - clamp(proc_grain, 0.0, 1.0)) * 0.28, 0.0, 1.0));
	float macro_ao = mix(0.80, 1.0, smoothstep(0.18, 0.72, d_broad * 0.5 + d_macro * 0.5));
	float road_edge_ao = 1.0 - sin(clamp(road, 0.0, 1.0) * 3.14159) * 0.14;
	float combined_ao = rock_ao * mix(1.0, cavity_ao, steep * 0.65 + 0.35) * macro_ao * road_edge_ao;
	AO = clamp(mix(1.0, combined_ao, ao_strength), 0.42, 1.0);
	AO_LIGHT_AFFECT = 0.52;

	// 4. Mapa de Rugosidade (Roughness Map) completo por tipo de superfície (solo, rocha ORM, estrada, neve, margem molhada).
	float r_g1 = texture(terrain_roughness_tex, v_world_pos.xz * 0.095).r;
	float r_g2 = texture(terrain_roughness_tex, v_world_pos.xz * 0.27 + vec2(0.53, 0.19)).r;
	float ground_rough = clamp(mix(roughness_value * 0.76, roughness_value * 1.08, r_g1 * 0.65 + r_g2 * 0.35), 0.42, 0.97);
	float rough = mix(ground_rough, rock_rough, steep * 0.85);
	rough = mix(rough, road_rough, road * 0.82);
	rough = mix(rough, mix(0.36, 0.56, r_g2), snow * 0.85);
	rough = mix(rough, mix(0.14, 0.28, r_g2), wet * 0.85);
	ROUGHNESS = clamp(rough, 0.12, 0.98);

	float spec = mix(0.16, 0.08, rough);
	spec = mix(spec, 0.34, snow * 0.85);
	spec = mix(spec, 0.64, wet * 0.88);
	SPECULAR = spec;
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float banded = floor(ndl * bands + 0.15) / max(bands - 1.0, 1.0);
	banded = clamp(banded, 0.0, 1.0);
	banded = mix(banded, ndl, softness);

	// Sombras frias e ricas (azul-índigo sutil; mais azuladas na neve) + luz solar quente.
	float snow_m = clamp(max(v_masks.y, season_snow * 0.75), 0.0, 1.0);
	vec3 shadow_col = mix(vec3(0.75, 0.84, 1.05), vec3(0.70, 0.84, 1.14), snow_m);
	vec3 lit_tint = mix(shadow_col, vec3(1.07, 1.02, 0.92), banded);

	// Dispersão suave no horizonte (rim light solar em gramados, encostas e cristais de neve).
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.4) * ndl * ATTENUATION;
	vec3 rim_col = mix(vec3(0.28, 0.32, 0.20), vec3(0.46, 0.56, 0.72), snow_m);

	DIFFUSE_LIGHT += (banded * ATTENUATION * lit_tint + rim * rim_col * 0.24) * LIGHT_COLOR / PI;

	// Especular orientado pela rugosidade real (margens molhadas, pedras úmidas e neve cristalina).
	float wet_m = clamp(v_masks.z, 0.0, 1.0);
	float spec_mask = max(wet_m * 0.82, max(snow_m * 0.38, (1.0 - ROUGHNESS) * 0.22));
	if (spec_mask > 0.02 && ATTENUATION > 0.05) {
		vec3 half_v = normalize(LIGHT + VIEW);
		float ndh = clamp(dot(NORMAL, half_v), 0.0, 1.0);
		float shine = mix(24.0, 84.0, clamp(1.0 - ROUGHNESS, 0.0, 1.0));
		SPECULAR_LIGHT += pow(ndh, shine) * spec_mask * ATTENUATION * LIGHT_COLOR * 0.48;
	}
}
