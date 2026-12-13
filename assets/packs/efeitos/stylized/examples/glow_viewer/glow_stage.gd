class_name GlowStage
## Dresses the preview stage for the glow pack: dark blue-grey backdrop, a one-metre grid floor
## that fades with distance, no dummies. Call GlowStage.dress(stage) after the stage entered the tree.


static func dress(stage: Node3D) -> void:
	var we := stage.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if we != null and we.environment != null:
		var e := we.environment
		e.background_mode = Environment.BG_COLOR
		var compat := RenderingServer.get_current_rendering_method() == "gl_compatibility"
		# Compatibility tonemaps brighter than Forward+: a darker backdrop and a stronger grid give the same look
		e.background_color = Color(0.012, 0.014, 0.024) if compat else Color(0.035, 0.04, 0.06)
		e.ambient_light_energy = 0.25
		e.fog_enabled = false
		e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		e.glow_enabled = true
		e.glow_intensity = 1.1
		e.glow_strength = 1.0
		e.glow_bloom = 0.18
		e.glow_hdr_threshold = 0.8
		e.glow_hdr_scale = 2.5
		e.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	var ground := stage.get_node_or_null("Ground") as MeshInstance3D
	if ground != null:
		var m := ShaderMaterial.new()
		m.shader = load("res://examples/glow_viewer/glow_grid.gdshader")
		m.set_shader_parameter("grid_gain", 5.0 if RenderingServer.get_current_rendering_method() == "gl_compatibility" else 1.0)
		ground.material_override = m
	for n in ["Caster", "CastPoint", "Target", "ExtraTarget1", "ExtraTarget2"]:
		var node := stage.get_node_or_null(n) as Node3D
		if node != null:
			node.visible = false
