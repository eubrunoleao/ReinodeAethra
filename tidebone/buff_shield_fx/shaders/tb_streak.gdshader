// Tidebone VFX - stretched particle (velocity-aligned, camera-facing).
// Use with GPUParticles3D + ParticleProcessMaterial.particle_flag_align_y = true.
// The quad's Y axis follows the particle velocity; X turns towards the camera.
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D tex : source_color, filter_linear_mipmap, hint_default_white;

void vertex() {
	vec3 axis = MODEL_MATRIX[1].xyz;
	float len = length(axis);
	axis = len > 0.00001 ? axis / len : vec3(0.0, 1.0, 0.0);
	float wid = length(MODEL_MATRIX[0].xyz);
	vec3 center = MODEL_MATRIX[3].xyz;
	vec3 to_cam = normalize(INV_VIEW_MATRIX[3].xyz - center);
	vec3 side = cross(axis, to_cam);
	side = length(side) > 0.00001 ? normalize(side) : INV_VIEW_MATRIX[0].xyz;
	vec3 wpos = center + side * VERTEX.x * wid + axis * VERTEX.y * len;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wpos, 1.0);
}

void fragment() {
	vec4 t = texture(tex, UV);
	ALBEDO = COLOR.rgb * t.rgb;
	ALPHA = COLOR.a * t.a;
}
