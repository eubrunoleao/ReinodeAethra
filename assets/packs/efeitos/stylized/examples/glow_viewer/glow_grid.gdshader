shader_type spatial;
// Showcase floor: dark blue-grey with a one-metre grid (and a stronger line every five metres)
// that fades into the backdrop with distance. Self-lit, so it looks the same on every renderer.
render_mode unshaded;

uniform float grid_gain = 1.0;
varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 g = abs(fract(world_pos.xz) - 0.5);
	float aa = fwidth(world_pos.x) * 1.5;
	float line = smoothstep(0.5 - aa - 0.05, 0.5 - aa, max(g.x, g.y)) * 0.35;
	vec2 g5 = abs(fract(world_pos.xz / 5.0) - 0.5);
	float major = smoothstep(0.5 - aa * 0.2 - 0.02, 0.5 - aa * 0.2, max(g5.x, g5.y)) * 0.35;
	float d = length(world_pos.xz);
	float fade = 1.0 - smoothstep(6.0, 22.0, d);
	vec3 base = vec3(0.006, 0.007, 0.012) * (1.0 + (grid_gain - 1.0) * 0.5);
	vec3 col = base + (vec3(0.03, 0.035, 0.06) * line + vec3(0.05, 0.06, 0.1) * major) * fade * grid_gain;
	// toward the horizon the floor melts into the backdrop colour
	col = mix(vec3(0.0035, 0.004, 0.0075) * grid_gain * 0.5, col, 1.0 - smoothstep(18.0, 45.0, d));
	ALBEDO = col;
}
