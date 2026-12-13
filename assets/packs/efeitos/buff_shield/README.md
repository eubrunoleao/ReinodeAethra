# Tidebone Buff & Shield FX Lite for Godot 4

This is the free **Lite** version: 3 of the 16 effects in one colour each. The full pack has all 16 effects in 2 colourways (32 scenes) and uses the same folder layout, so it can be copied over the Lite folder.

3 ready-to-use 3D particle effects for RPG support skills: buffs, shields, debuffs, casts and level-up moments.
Every effect is a plain Godot scene: a `Node3D` root with 4 `GPUParticles3D` children, `ParticleProcessMaterial`s you can edit in the Inspector,
shared materials and PNG textures. No plugins, no C#, no addons.

## Requirements
- Godot **4.3 or newer** (tested with 4.3 and 4.7).
- Renderers: Compatibility, Mobile and Forward+ (all three rendered in our tests, see "What was tested").
- 2D games: not included (these are 3D effects).

## Quick start
1. Copy the folder `tidebone/buff_shield_fx/` into your project (keep the path, or move it with Godot's FileSystem dock so references update).
2. Instance any scene from `tidebone/buff_shield_fx/effects/` as a child of your character. Origin = floor between the feet; the character faces +Z (Godot `MODEL_FRONT`).
3. Run `tidebone/buff_shield_fx/demo/demo.tscn` (it is also the main scene of the included project): Left/Right switches effects, Space replays, mouse wheel zooms.

```gdscript
# play a one-shot on a character and let it clean itself up
var fx = preload("res://tidebone/buff_shield_fx/effects/LevelUp_Gold.tscn").instantiate()
fx.free_when_done = true
character.add_child(fx)          # autoplay starts it

# looping aura: keep a reference and stop it later
var aura = preload("res://tidebone/buff_shield_fx/effects/Poison_Toxic.tscn").instantiate()
character.add_child(aura)
aura.stop()                      # or aura.queue_free()
```

## The effect root script (`scripts/tb_vfx_effect.gd`)
| property / method | meaning |
|---|---|
| `autoplay` | start when the node enters the tree (default on) |
| `looping` | true for auras, false for one-shots (set per scene) |
| `duration` | length of a one-shot in seconds |
| `free_when_done` | one-shots: `queue_free()` after the last particle died |
| `repeat`, `repeat_gap` | one-shots: replay forever (used by the demo) |
| `play()`, `stop()`, signal `finished` | restart, stop emitting, one-shot finished |

Some emitters start later than others (for example the flash at the end of Level Up). The delay is stored as node metadata `tb_delay` on the emitter and handled by the root script. If you remove the script, those emitters will not start on their own.

## Effects (3 scenes, 12 emitters)
| scene | effect | type | emitters | max particles | length |
|---|---|---|---|---|---|
| `AttackUp_Ember` | Attack Up (aura) | loop | 4 | 57 | 2.0 s |
| `ShieldBubble_Azure` | Shield Bubble (loop) | loop | 4 | 62 | 4.0 s |
| `LevelUp_Gold` | Level Up | one-shot | 4 | 162 | 2.4 s |

## Folders
- `effects/` the scenes - `materials/` shared particle materials (.tres) - `textures/` PNG textures (white with alpha, tinted by the particle colour)
- `shaders/tb_streak.gdshader` velocity-stretched particles (used by streaks and beams) - `scripts/tb_vfx_effect.gd` root script - `demo/` demo scene and the grey stand-in figure

## Tips
- Scale: the effects are sized for a ~1.7 m character. Scale the root node to resize.
- Colours: change `color` / `color_ramp` in the emitter's process material, or duplicate a scene for a new colourway.
- Glow: the effects are additive and look good without post-processing. With `Environment.glow_enabled` they get brighter halos (not used in our pictures).
- Performance: 4 emitter nodes and at most 162 particles (sum of `amount`) per effect.

## What was tested (honest list)
- Godot 4.3.0 and 4.7.2 on Linux: project import, every scene loads and instantiates, every emitter has a process material, mesh, material and texture; 90 frames run.
- Rendered captures of all scenes in Compatibility (OpenGL 3), Forward+ and Mobile (Vulkan), software renderer (llvmpipe/lavapipe). The listing pictures are these captures.
- Not tested: Windows, macOS, mobile devices, web export, real GPUs, Godot 4.4-4.6.
- These effects were first made for our Unity package; the Godot version is a conversion of the same presets. Drag, noise and stretched particles are approximations of the Unity modules, so the two versions look similar but not identical.
- Godot 4.3 only: running the demo in `--headless` mode prints "Parameter m is null" errors for the stand-in figure's primitive meshes (dummy renderer). With a real renderer there are no errors.

## Credits / origin
Made by Tidebone Studio. Particle settings, textures, scripts and shader were generated from our own code (written with the help of an AI coding assistant, Claude); no image-generation AI, no third-party assets.
License: see LICENSE.txt.
