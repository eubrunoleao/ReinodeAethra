shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// Terreno hand-painted PBR estilizado de alta qualidade:
// - Projeção triplanar com textura PBR + normal map reais de rocha em encostas, cânions e montanhas
// - Estradas com textura real de alvenaria/cascalho + bordas orgânicas
// - Pinceladas multi-escala, micro-relevo na normal e oclusão de fendas (AO)
// - Iluminação estilizada suave com sombras azul-frias, luz quente, rim light de gramado e brilho em neve/margens úmidas

uniform vec3 tint : source_color = vec3(1.0);
uniform float bands : hint_range(2.0, 6.0) = 4.0;
uniform float softness : hint_range(0.0, 1.0) = 0.48;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.86;
uniform sampler2D detail_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_albedo_tex : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D road_albedo_tex : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D road_normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float detail_strength : hint_range(0.0, 1.0) = 0.56;
uniform float saturation_boost : hint_range(0.5, 2.0) = 1.18;
uniform float bump_strength : hint_range(0.0, 0.8) = 0.34;
uniform vec3 season_tint = vec3(1.0);
uniform float season_snow : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_color;
varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying vec4 v_masks; // x=road, y=snow, z=wet, w=ember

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
	// Reorienta normais tangentes para o espaço do mundo em cada plano triplanar.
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
	float steep = smoothstep(0.20, 0.56, 1.0 - clamp(wn.y, 0.0, 1.0));
	float road = clamp(v_masks.x, 0.0, 1.0);
	float snow = clamp(v_masks.y, 0.0, 1.0);
	float wet = clamp(max(v_masks.z, 1.0 - smoothstep(0.0, 1.8, v_world_pos.y)), 0.0, 1.0);
	float ember = clamp(v_masks.w, 0.0, 1.0);

	// Pesos triplanares suaves para encostas e falésias.
	vec3 tw = pow(abs(wn), vec3(4.0));
	tw /= max(tw.x + tw.y + tw.z, 0.0001);

	// Três escalas orgânicas de pincelada no espaço do mundo.
	float d_broad = texture(detail_tex, v_world_pos.xz * 0.0042).r;
	float d_macro = texture(detail_tex, v_world_pos.xz * 0.022 + vec2(0.37, 0.19)).r;
	float d_micro = texture(detail_tex, v_world_pos.xz * 0.145 - vec2(0.11, 0.43)).r;
	float d_fine  = texture(detail_tex, v_world_pos.xz * 0.36 + vec2(0.61, 0.27)).r;

	// Textura PBR real de rocha nas encostas/montanhas (triplanar sem estiramento).
	vec3 rock_pbr = vec3(1.0);
	if (steep > 0.02) {
		float tri_macro = sample_triplanar_r(detail_tex, v_world_pos + vec3(11.3, 4.7, 7.1), tw, 0.028);
		float tri_micro = sample_triplanar_r(detail_tex, v_world_pos - vec3(3.1, 8.9, 5.4), tw, 0.15);
		d_macro = mix(d_macro, tri_macro, steep);
		d_micro = mix(d_micro, tri_micro, steep);
		vec3 rt_col = sample_triplanar_rgb(rock_albedo_tex, v_world_pos, tw, 0.16);
		float rt_lum = dot(rt_col, vec3(0.299, 0.587, 0.114));
		rock_pbr = mix(vec3(1.0), vec3(0.62 + rt_lum * 0.68) * (0.84 + rt_col * 0.32), steep * 0.85);
	}

	float detail = d_broad * 0.34 + d_macro * 0.34 + d_micro * 0.20 + d_fine * 0.12;

	// Cobertura sazonal (neve nas planícies no inverno, preservando terras vulcânicas dracônicas e paredes verticais).
	float draco_heat = 1.0 - smoothstep(1250.0, 1850.0, length(v_world_pos.xz - vec2(2900.0, 1900.0)));
	float winter_patch = smoothstep(0.18, 0.64, d_broad * 0.55 + d_macro * 0.45 + season_snow * 0.36);
	float winter_snow = season_snow * (1.0 - steep * 0.82) * (1.0 - ember) * (1.0 - draco_heat * 0.92)
			* smoothstep(0.5, 4.2, v_world_pos.y) * winter_patch;
	snow = max(snow, winter_snow);

	// Variação cromática rica de prados (manchas ensolaradas quentes vs sombras frescas de grama).
	vec3 warm_shift = vec3(1.08, 1.05, 0.88);
	vec3 cool_shift = vec3(0.84, 0.95, 0.98);
	vec3 patch_tint = mix(cool_shift, warm_shift, smoothstep(0.24, 0.76, d_broad * 0.65 + d_macro * 0.35));
	patch_tint = mix(patch_tint, vec3(1.0), clamp(road * 0.75 + snow * 0.70, 0.0, 1.0));

	// Estrias geológicas e fissuras esculpidas em encostas, cânions e falésias.
	float strata = sin(v_world_pos.y * 1.15 + d_macro * 5.2) * 0.5 + 0.5;
	float crevice = smoothstep(0.15, 0.55, d_micro);
	float rock_shade = mix(1.0, (0.64 + strata * 0.38) * (0.82 + crevice * 0.24), steep);

	// Estradas com textura real de pedra/cascalho batido e variação orgânica.
	vec3 road_mod = vec3(1.0);
	if (road > 0.02) {
		vec3 rd_tex = texture(road_albedo_tex, v_world_pos.xz * 0.28).rgb;
		float rd_lum = dot(rd_tex, vec3(0.299, 0.587, 0.114));
		road_mod = mix(vec3(1.0), vec3(0.72 + rd_lum * 0.48) * (0.90 + d_fine * 0.22), road);
	}

	// Normal detalhada: combina normal PBR real de rocha/estrada + micro-relevo procedural com atenuação à distância.
	float cam_dist = length(VERTEX);
	float bump_fade = 1.0 - smoothstep(48.0, 155.0, cam_dist);
	if (bump_fade > 0.01 && bump_strength > 0.001) {
		vec3 wn_mod = wn;
		if (steep > 0.04) {
			wn_mod = sample_triplanar_world_normal(rock_normal_tex, v_world_pos, wn_mod, tw, 0.16, steep * 0.55 * bump_fade);
		}
		if (road > 0.04) {
			vec3 rn = texture(road_normal_tex, v_world_pos.xz * 0.28).xyz * 2.0 - 1.0;
			wn_mod = normalize(wn_mod + vec3(rn.x, 0.0, rn.y) * (road * 0.38 * bump_fade));
		}
		float eps = 0.45;
		float h_c = d_micro * 0.65 + d_fine * 0.35;
		float h_x = texture(detail_tex, (v_world_pos.xz + vec2(eps, 0.0)) * 0.145 - vec2(0.11, 0.43)).r * 0.65
				  + texture(detail_tex, (v_world_pos.xz + vec2(eps, 0.0)) * 0.36 + vec2(0.61, 0.27)).r * 0.35;
		float h_z = texture(detail_tex, (v_world_pos.xz + vec2(0.0, eps)) * 0.145 - vec2(0.11, 0.43)).r * 0.65
				  + texture(detail_tex, (v_world_pos.xz + vec2(0.0, eps)) * 0.36 + vec2(0.61, 0.27)).r * 0.35;
		float strata_dy = cos(v_world_pos.y * 1.15 + d_macro * 5.2) * 0.42 * steep;
		float amp = bump_strength * mix(0.75, 1.40, steep) * (1.0 - snow * 0.62) * bump_fade;
		vec3 world_bump = vec3((h_c - h_x) * amp, strata_dy * amp, (h_c - h_z) * amp);
		vec3 final_wn = normalize(wn_mod + world_bump);
		NORMAL = normalize((VIEW_MATRIX * vec4(final_wn, 0.0)).xyz);
	}

	vec3 base = v_color * tint * patch_tint;
	vec3 eff_season = mix(vec3(1.0), season_tint, (1.0 - road * 0.65) * (1.0 - snow * 0.80) * (1.0 - draco_heat * 0.85));
	base *= eff_season;
	float lum = dot(base, vec3(0.299, 0.587, 0.114));
	base = mix(vec3(lum), base, mix(saturation_boost, 1.05, snow * 0.8));
	base *= mix(1.0, 0.72 + detail * 0.56, detail_strength) * rock_shade * rock_pbr * road_mod;
	base = mix(base, vec3(0.88, 0.93, 0.99) * (0.86 + detail * 0.24), winter_snow * (1.0 - road * 0.52) * 0.90);
	base = mix(base, base * 0.64, wet * 0.62);

	// Brilho sutil das fissuras vulcânicas perto do Vulcão de Ragnar.
	if (ember > 0.02) {
		float pulse = 0.78 + 0.22 * sin(TIME * 2.4 + d_broad * 9.0);
		float glow_mask = ember * smoothstep(0.30, 0.76, d_micro + 0.25);
		EMISSION = vec3(1.0, 0.34, 0.06) * glow_mask * pulse * 1.45;
	}

	ALBEDO = clamp(base, vec3(0.0), vec3(1.0));
	// Oclusão sutil de fendas em rochas e relevo fino para profundidade tridimensional.
	AO = clamp(mix(1.0, 0.72 + crevice * 0.28, steep * 0.70 + (1.0 - detail) * 0.25), 0.55, 1.0);
	AO_LIGHT_AFFECT = 0.40;

	float rough = roughness_value;
	rough = mix(rough, 0.78, road * 0.70);
	rough = mix(rough, 0.48, snow * 0.85);
	rough = mix(rough, 0.24, wet * 0.80);
	ROUGHNESS = rough;

	float spec = 0.12;
	spec = mix(spec, 0.30, snow * 0.85);
	spec = mix(spec, 0.56, wet * 0.85);
	SPECULAR = spec;
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float banded = floor(ndl * bands + 0.15) / max(bands - 1.0, 1.0);
	banded = clamp(banded, 0.0, 1.0);
	banded = mix(banded, ndl, softness);

	// Sombras frias e ricas (azul-índigo sutil; mais azuladas na neve) + luz solar quente.
	float snow_m = clamp(max(v_masks.y, season_snow * 0.75), 0.0, 1.0);
	vec3 shadow_col = mix(vec3(0.76, 0.84, 1.04), vec3(0.72, 0.85, 1.12), snow_m);
	vec3 lit_tint = mix(shadow_col, vec3(1.06, 1.02, 0.93), banded);

	// Rim light suave no horizonte para destacar silhuetas de colinas, gramados e neve.
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.6) * ndl * ATTENUATION;
	vec3 rim_col = mix(vec3(0.24, 0.28, 0.18), vec3(0.42, 0.52, 0.66), snow_m);

	DIFFUSE_LIGHT += (banded * ATTENUATION * lit_tint + rim * rim_col * 0.22) * LIGHT_COLOR / PI;

	// Especular estilizado nítido nas margens úmidas e neve cristalina.
	float wet_m = clamp(v_masks.z, 0.0, 1.0);
	float spec_mask = max(wet_m * 0.75, snow_m * 0.32);
	if (spec_mask > 0.02 && ATTENUATION > 0.05) {
		vec3 half_v = normalize(LIGHT + VIEW);
		float ndh = clamp(dot(NORMAL, half_v), 0.0, 1.0);
		float shine = mix(28.0, 72.0, wet_m);
		SPECULAR_LIGHT += pow(ndh, shine) * spec_mask * ATTENUATION * LIGHT_COLOR * 0.45;
	}
}
