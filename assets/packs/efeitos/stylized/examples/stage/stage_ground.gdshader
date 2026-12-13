shader_type spatial;
// Dark flagstone floor for the preview stage (lit, so effect flashes light it up).

uniform sampler2D crackle_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec4 stone_a : source_color = vec4(0.16, 0.15, 0.17, 1.0);
uniform vec4 stone_b : source_color = vec4(0.10, 0.095, 0.115, 1.0);
uniform vec4 grout : source_color = vec4(0.035, 0.032, 0.04, 1.0);
uniform float tile_scale = 0.16;
uniform float grout_width : hint_range(0.0, 1.0) = 0.82;
// darker toward the edge of the stage
uniform float vignette_radius = 16.0;

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = v_world.xz * tile_scale;
	float c = texture(crackle_tex, p).r;
	float n = texture(noise_tex, p * 0.37).r;
	float fine = texture(noise_tex, p * 3.1).r;
	float g = smoothstep(grout_width, grout_width + 0.08, c);
	vec3 stone = mix(stone_b.rgb, stone_a.rgb, smoothstep(0.3, 0.75, n)) * (0.85 + 0.3 * fine);
	float fade = 1.0 - smoothstep(vignette_radius * 0.4, vignette_radius, length(v_world.xz));
	ALBEDO = mix(stone, grout.rgb, g) * (0.35 + 0.65 * fade);
	ROUGHNESS = mix(0.82, 1.0, g);
	SPECULAR = 0.3;
}
