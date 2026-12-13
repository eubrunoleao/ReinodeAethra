# TinyLantern Glow VFX for Godot 4 (free)

**100 drop-in 3D effect scenes**: 20 effects x 5 elements (Fire, Ice, Shock, Poison, Void). Additive glow with bloom, no external textures, one `.tscn` per effect. Runs in Forward+ (desktop) and Compatibility (WebGL 2 / web exports).

Pay what you want. If it helps your game, a tip or a rating is appreciated.

## Requirements

- Godot 4.7+ (tested in 4.7.2)
- Renderers: Forward+ and Compatibility / Web

## Quick start

1. Open this folder as a project in Godot (it imports on the first launch). The main scene is the **glow viewer**: Left / Right changes element, Up / Down changes effect, Space replays.
2. To use the effects in your own game, copy `addons/stylized_vfx/` into your project's `res://addons/`. Nothing needs to be enabled under Project Settings -> Plugins; the runtime classes (`VFXEffect`, `VFXParticles`, `VFXMesh`, `VFXLight`, `VFXTrail`, `VFXLightning`) register themselves through `class_name`.
3. Drag any scene from `res://addons/stylized_vfx/effects_glow/<group>/` into your level. Every effect root is a `VFXEffect` with `autoplay = true`.

For the bloom look, enable glow in your `WorldEnvironment` (`glow_enabled`, `glow_hdr_threshold` about 0.8, `glow_blend_mode` additive). `examples/glow_viewer/glow_stage.gd` shows the settings used in the screenshots.

## Spawn from code

```gdscript
VFXEffect.spawn_at(
	preload("res://addons/stylized_vfx/effects_glow/impact/hit_spark_fire.tscn"),
	get_tree().current_scene,
	hit_position
)
```

`spawn()` and `spawn_at()` free the effect when it finishes. Looping effects (aura, rune circle, portal, curse) keep running until you call `stop()`.

## What is inside

Scenes are named `<effect>_<element>.tscn`, for example `slash_arc_ice.tscn`.

| Group | Effects |
|---|---|
| `impact/` | hit_spark, burst_nova, muzzle_flash, ground_shock |
| `slash/` | slash_arc, slash_cross |
| `shield/` | shield_bubble, shield_hit |
| `portal/` | portal |
| `heal/` | heal_pulse |
| `projectile/` | orb |
| `buff/` | charge_up, aura_buff, level_up, debuff_curse |
| `item/` | pickup_sparkle |
| `ground/` | rune_circle, light_pillar, summon_circle |
| `motion/` | dash_burst |

Each element has its own signature layers instead of a recolour: fire throws flames and embers, ice grows crystal shards and snow, shock arcs lightning, poison bubbles up a cloud, void pulls motes inward into dark smoke. Magic circles are drawn per element (octagram, hexagram, triangle arcs, pentagon, heptagon).

## AI disclosure

The code and the effect scenes were built with an AI coding assistant and checked by running them in Godot (headless tests plus real GPU renders on Forward+ and Compatibility). There are no AI-generated images or textures in the package.

## Want more?

**Stylized Combat VFX** is the paid sibling: 14 cel-shaded spells (fireball, meteor, ice shard, lightning, tornado, holy pillar...) with solid toon smoke and fire, projectiles, chain lightning, shield hits and a web demo.

https://tinylanterndev.itch.io/stylized-combat-vfx

## License

See `LICENSE.txt`. Free to use in commercial and non-commercial games; do not resell or redistribute the files themselves.
