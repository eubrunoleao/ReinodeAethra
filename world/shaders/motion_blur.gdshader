shader_type canvas_item;
// Desfoque de Movimento (Motion Blur) em pós-processamento 2D pós-3D (CanvasLayer 0):
// - Executa sobre a cena 3D completa (incluindo água transparente, reflexo planar, partículas e luz volumétrica)
// - Nunca borra a interface/HUD (que vive em CanvasLayers >= 1) nem contamina o Reflexo Planar
// - Reprojeção exata de raio 3D para giros de câmera + blur radial suave em corrida/galope/voo
// - Protege a nitidez do personagem no centro e faz early-exit (1 amostra) quando parado!

uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
uniform mat3 cur_to_prev_rot;
uniform float tan_half_fov = 0.7002;
uniform float aspect = 1.7778;
uniform float forward_blur = 0.0;
uniform vec2 strafe_blur = vec2(0.0);
uniform float blur_strength : hint_range(0.0, 1.5) = 0.45;
uniform float max_blur_uv : hint_range(0.004, 0.05) = 0.022;
uniform int sample_count : hint_range(4, 12) = 8;

float ign_noise(vec2 p) {
	return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715))));
}

void fragment() {
	vec3 center_col = texture(screen_tex, SCREEN_UV).rgb;
	if (blur_strength <= 0.002) {
		COLOR = vec4(center_col, 1.0);
	} else {
		// 1. Reprojeção de raio 3D da rotação da câmera (preserva perspectiva exata nas bordas!).
		vec2 ndc = vec2(SCREEN_UV.x * 2.0 - 1.0, 1.0 - SCREEN_UV.y * 2.0);
		vec3 ray_view = normalize(vec3(ndc.x * aspect * tan_half_fov, ndc.y * tan_half_fov, -1.0));
		vec3 prev_ray = cur_to_prev_rot * ray_view;
		float inv_z = 1.0 / max(-prev_ray.z, 0.08);
		vec2 prev_ndc = vec2(
			(prev_ray.x * inv_z) / max(aspect * tan_half_fov, 0.001),
			(prev_ray.y * inv_z) / max(tan_half_fov, 0.001)
		);
		vec2 prev_uv = vec2(prev_ndc.x * 0.5 + 0.5, 0.5 - prev_ndc.y * 0.5);
		vec2 rot_vel = SCREEN_UV - prev_uv;

		// 2. Velocidade radial de corrida/galope + deslocamento lateral (protegendo o personagem no centro).
		vec2 from_hero = SCREEN_UV - vec2(0.5, 0.54);
		float hero_guard = smoothstep(0.10, 0.34, length(from_hero));
		vec2 from_ctr = SCREEN_UV - vec2(0.5, 0.5);
		float radial_w = smoothstep(0.12, 0.58, length(from_ctr));
		vec2 move_vel = from_ctr * forward_blur * radial_w + strafe_blur * (0.30 + 0.70 * radial_w);

		vec2 vel = (rot_vel * mix(0.35, 1.0, hero_guard) + move_vel * hero_guard) * blur_strength;
		float speed = length(vel);
		if (speed < 0.00075) {
			COLOR = vec4(center_col, 1.0);
		} else {
			if (speed > max_blur_uv) {
				vel *= max_blur_uv / speed;
			}
			float jitter = ign_noise(FRAGCOORD.xy) - 0.5;
			int n = clamp(sample_count, 4, 12);
			vec3 acc = center_col;
			float w_sum = 1.0;
			float inv_n = 1.0 / float(n);
			for (int i = 0; i < 12; i++) {
				if (i >= n) {
					break;
				}
				float t = ((float(i) + 0.5 + jitter) * inv_n) - 0.5;
				vec2 suv = clamp(SCREEN_UV + vel * t, vec2(0.001), vec2(0.999));
				float w = 1.0 - abs(t) * 0.65;
				acc += texture(screen_tex, suv).rgb * w;
				w_sum += w;
			}
			COLOR = vec4(acc / w_sum, 1.0);
		}
	}
}
