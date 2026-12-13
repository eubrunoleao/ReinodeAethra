// Shared helpers for every Stylized Combat VFX shader.
// Works in Forward+, Mobile and Compatibility (no loops with dynamic bounds, no compute).

// Particle data written by ParticleProcessMaterial:
//   INSTANCE_CUSTOM.x = rotation angle (radians), INSTANCE_CUSTOM.y = age / lifetime (0..1).

vec2 vfx_rotate(vec2 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

float vfx_hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

// Smooth 3D value noise in [0, 1].
float vfx_noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = vfx_hash13(i);
	float n100 = vfx_hash13(i + vec3(1.0, 0.0, 0.0));
	float n010 = vfx_hash13(i + vec3(0.0, 1.0, 0.0));
	float n110 = vfx_hash13(i + vec3(1.0, 1.0, 0.0));
	float n001 = vfx_hash13(i + vec3(0.0, 0.0, 1.0));
	float n101 = vfx_hash13(i + vec3(1.0, 0.0, 1.0));
	float n011 = vfx_hash13(i + vec3(0.0, 1.0, 1.0));
	float n111 = vfx_hash13(i + vec3(1.0, 1.0, 1.0));
	return mix(mix(mix(n000, n100, f.x), mix(n010, n110, f.x), f.y),
			mix(mix(n001, n101, f.x), mix(n011, n111, f.x), f.y), f.z);
}

// Two octaves, still cheap.
float vfx_fbm3(vec3 p) {
	return vfx_noise3(p) * 0.65 + vfx_noise3(p * 2.17 + 7.3) * 0.35;
}

// Band [a0..a1] rising, [b0..b1] falling. Use for soft edges along a UV axis.
float vfx_band(float v, vec4 e) {
	return smoothstep(e.x, e.y, v) * (1.0 - smoothstep(e.z, e.w, v));
}

// Alpha erosion: shape in [0, 1] is eaten from its low values up as threshold grows.
float vfx_erode(float shape, float threshold, float softness) {
	return smoothstep(threshold, threshold + max(softness, 0.001), shape);
}

// Camera-facing basis for a particle quad (keeps the particle scale).
// mode 1: full billboard. mode 2: billboard that keeps the particle's Y axis (velocity aligned).
mat4 vfx_billboard(mat4 model, mat4 inv_view, int mode) {
	vec3 pos = model[3].xyz;
	vec3 sx = vec3(length(model[0].xyz), length(model[1].xyz), length(model[2].xyz));
	vec3 x_axis;
	vec3 y_axis;
	vec3 z_axis;
	if (mode == 2) {
		y_axis = model[1].xyz / max(sx.y, 1e-5);
		vec3 to_cam = normalize(inv_view[3].xyz - pos);
		x_axis = cross(y_axis, to_cam);
		float lx = length(x_axis);
		x_axis = lx > 1e-4 ? x_axis / lx : normalize(inv_view[0].xyz);
		z_axis = cross(x_axis, y_axis);
	} else {
		x_axis = normalize(inv_view[0].xyz);
		y_axis = normalize(inv_view[1].xyz);
		z_axis = normalize(inv_view[2].xyz);
	}
	return mat4(vec4(x_axis * sx.x, 0.0), vec4(y_axis * sx.y, 0.0), vec4(z_axis * sx.z, 0.0), vec4(pos, 1.0));
}

// Linear view depth of the opaque scene behind the fragment (for soft particles / intersections).
float vfx_scene_depth(sampler2D depth_tex, vec2 screen_uv, mat4 inv_projection) {
	float d = textureLod(depth_tex, screen_uv, 0.0).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(screen_uv, d) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(screen_uv * 2.0 - 1.0, d);
#endif
	vec4 v = inv_projection * vec4(ndc, 1.0);
	return -v.z / v.w;
}

// Sideways bend of a column at height h (meters above its base) at time t: the base stays put and
// waves travel up the column. s = (reach at full height in m, full height in m, waves per m, speed).
// Keep in sync with VFXSway.offset() (vfx_sway.gd), which moves particle emitters along the curve.
vec2 vfx_sway(float h, vec4 s, float t) {
	float k = smoothstep(0.0, max(s.y, 0.001), h);
	float ph = h * s.z * 6.2831853;
	vec2 o = vec2(sin(t * s.w - ph) + 0.45 * sin(t * s.w * 1.73 - ph * 1.9 + 1.3),
			cos(t * s.w * 0.87 - ph * 1.1 + 0.6) + 0.45 * cos(t * s.w * 1.41 - ph * 2.3 + 2.1));
	return o * (s.x / 1.45) * k;
}

vec3 vfx_ramp(sampler2D ramp, float t) {
	return textureLod(ramp, vec2(clamp(t, 0.002, 0.998), 0.5), 0.0).rgb;
}
