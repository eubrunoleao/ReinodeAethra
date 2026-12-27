extends Node
## Verifica se cada script do mundo compila, imprimindo OK/FALHOU.
## Erros de sintaxe detalhados aparecem no log com a linha exata.

const FILES := [
	"res://world/settlements/settlement_streamer.gd",
	"res://world/settlements/house_factory.gd",
	"res://world/world_root.gd",
	"res://world/core/world_map.gd",
	"res://world/core/chunk_manager.gd",
	"res://world/core/waterways_builder.gd",
	"res://world/core/world_horizon.gd",
	"res://world/core/world_atmosphere.gd",
	"res://world/core/world_audio.gd",
	"res://world/core/world_effects.gd",
	"res://world/core/world_landmarks.gd",
	"res://world/core/world_caravans.gd",
	"res://world/core/lake_ferry.gd",
	"res://world/core/sailing_system.gd",
	"res://world/core/trade_routes.gd",
	"res://world/core/traveler_camp.gd",
	"res://world/core/world_events.gd",
	"res://world/core/world_professions.gd",
	"res://world/core/world_merchants.gd",
	"res://world/core/world_combat_polish.gd",
	"res://world/core/world_interiors.gd",
	"res://world/core/world_dialogues.gd",
	"res://world/core/world_death_respawn.gd",
	"res://world/core/destructible_bridge.gd",
	"res://world/core/world_pois.gd",
	"res://world/core/world_enemies.gd",
	"res://world/core/world_fauna.gd",
	"res://world/core/spectator_camera.gd",
	"res://world/terrain/terrain_chunk.gd",
	"res://world/settlements/settlement_data.gd",
	"res://world/npc/wanderer.gd",
	"res://world/npc/world_monster.gd",
	"res://world/player/player_controller.gd",
	"res://world/player/mount_system.gd",
	"res://world/vfx/spell_vfx.gd",
	"res://world/ui/world_map_overlay.gd",
	"res://world/ui/world_hud_extras.gd",
	"res://world/combat/combat_data.gd",
	"res://world/combat/combat_calculator.gd",
	"res://world/combat/status_manager.gd",
	"res://world/combat/ability_cast.gd",
	"res://world/combat/combat_controller.gd",
	"res://world/combat/race_body_data.gd",
	"res://world/combat/combat_layers.gd",
	"res://world/combat/hurtbox.gd",
	"res://world/combat/hitbox.gd",
	"res://world/combat/level_scaling.gd",
	"res://world/combat/equipment_power.gd",
	"res://world/combat/pvp_rules.gd",
	"res://world/combat/fighter.gd",
	"res://world/combat/damage_system.gd",
	"res://world/combat/target_lock.gd",
	"res://world/combat/combat_input.gd",
	"res://world/combat/pvp_session.gd",
	"res://world/combat/weapon_manager.gd",
	"res://world/combat/skill_manager.gd",
	"res://world/combat/vfx_manager.gd",
	"res://world/ui/combat_hud.gd",
	"res://world/ui/combat_arc_gauge.gd",
	"res://tools/test_combat.gd",
	"res://tools/test_pvp.gd",
	"res://tools/animation_inventory.gd",
	"res://world/creatures/monster.gd",
	"res://world/creatures/creature_spawner.gd",
	"res://world/creatures/monster_animator.gd",
	"res://tools/test_monster_animation.gd",
	"res://tools/test_monster_damage.gd",
]

func _ready() -> void:
	var fails := 0
	for f in FILES:
		var s = load(f)
		var ok: bool = s != null
		if not ok:
			fails += 1
		print("CHECK %s -> %s" % [f, "OK" if ok else "FALHOU"])
	print("CHECK_DONE fails=%d" % fails)
	get_tree().quit()
