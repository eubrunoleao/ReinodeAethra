shader_type canvas_item;
// Recorta o retrato do HUD em círculo com borda suave.

void fragment() {
	vec2 p = UV - vec2(0.5);
	float d = length(p);
	float alpha = smoothstep(0.5, 0.47, d);
	if (alpha <= 0.001) {
		discard;
	}
	vec4 tex = texture(TEXTURE, UV);
	COLOR = vec4(tex.rgb, tex.a * alpha);
}
