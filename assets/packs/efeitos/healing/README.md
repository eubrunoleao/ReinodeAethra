# Tidebone Healing Magic FX Lite for Godot 4

This is the free **Lite** version: 3 of the 5 effects in one colourway each. The full pack has all 5 effects in 3 colourways (15 scenes) and uses the same folder layout, so it can be copied over the Lite folder.

3 ready-to-use 3D particle effect scenes for healing and holy magic: a heal pulse, a holy shield and a hand-cast circle.
Every effect is a plain Godot scene: a `Node3D` root with 4-6 `GPUParticles3D` children, `ParticleProcessMaterial`s you can edit in the Inspector,
shared materials and PNG textures. No plugins, no C#, no addons.

## Requirements
- Godot **4.3 or newer** (tested with 4.3 and 4.7).
- Renderers: Compatibility, Mobile and Forward+ (all three rendered in our tests, see "What was tested").
- 2D games: not included (these are 3D effects).

## Quick start
1. Copy the folder `tidebone/heal_magic_fx/` into your project (keep the path, or move it with Godot's FileSystem dock so references update).
2. Instance any scene from `tidebone/heal_magic_fx/effects/` as a child of your character. Origin = floor between the feet; the character faces +Z (Godot `MODEL_FRONT`). Exceptions: `HandCircle` (origin = palm centre, the circle faces +Z) and `Blessing` (origin = staff/hand tip, the beam shoots along +Z) are meant to be parented to a hand or staff.
3. Run `tidebone/heal_magic_fx/demo/demo.tscn` (it is also the main scene of the included project): Left/Right switches effects, Space replays, mouse wheel zooms.

```gdscript
# play a one-shot on a character and let it clean itself up
var fx = preload("res://tidebone/heal_magic_fx/effects/HealPulse_Holy.tscn").instantiate()
fx.free_when_done = true
character.add_child(fx)          # autoplay starts it

# looping effect: keep a reference and stop it later
var shield = preload("res://tidebone/heal_magic_fx/effects/Shield_Verdant.tscn").instantiate()
character.add_child(shield)
shield.stop()                    # or shield.queue_free()

# hand circle / blessing beam: add them as children of a hand bone (BoneAttachment3D) or your staff tip
var circle = preload("res://tidebone/heal_magic_fx/effects/HandCircle_Rose.tscn").instantiate()
hand_attachment.add_child(circle)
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

Some emitters start later than others (for example the crosses after the ring of a Heal Pulse). The delay is stored as node metadata `tb_delay` on the emitter and handled by the root script. If you remove the script, those emitters will not start on their own.

## Effects (3 scenes, 14 emitters)
| scene | effect | type | emitters | max particles | length |
|---|---|---|---|---|---|
| `HealPulse_Holy` | Heal Pulse | one-shot | 6 | 41 | 2.0 s |
| `Shield_Verdant` | Holy Shield | loop | 4 | 79 | 5.0 s |
| `HandCircle_Rose` | Hand Circle | loop | 4 | 25 | 4.7 s |

## Folders
- `effects/` the scenes - `materials/` shared particle materials (.tres) - `textures/` PNG textures (white with alpha, tinted by the particle colour)
- `shaders/tb_streak.gdshader` velocity-stretched particles (rain drops, beam streaks) - `shaders/tb_flip.gdshader` flipbook quad for the turning circle - `scripts/tb_vfx_effect.gd` root script - `demo/` demo scene and the grey stand-in figure

## Tips
- Scale: the effects are sized for a ~1.7 m character (hand circle ~0.3 m across). Scale the root node to resize.
- Colours: change `color` / `color_ramp` in the emitter's process material, or duplicate a scene for a new colourway.
- Glow: the effects are additive and look good without post-processing. With `Environment.glow_enabled` they get brighter halos (not used in our pictures).
- Performance: 4-6 emitter nodes and at most 79 particles (sum of `amount`) per effect.

## What was tested (honest list)
- Godot 4.3.0 and 4.7.2 on Linux: project import, every scene loads and instantiates, every emitter has a process material, mesh, material and texture; 90 frames run.
- Rendered captures of all scenes in Compatibility (OpenGL 3), Forward+ and Mobile (Vulkan), software renderer (llvmpipe/lavapipe). The listing pictures are these captures.
- Not tested: Windows, macOS, mobile devices, web export, real GPUs, Godot 4.4-4.6.
- These effects were first made for our Unity package; the Godot version is a conversion of the same presets. Drag, noise and stretched particles are approximations of the Unity modules, so the two versions look similar but not identical.
- Godot 4.3 only: running the demo in `--headless` mode prints "Parameter m is null" errors for the stand-in figure's primitive meshes (dummy renderer). With a real renderer there are no errors.

## Credits / origin
Made by Tidebone Studio. Particle settings, textures, scripts and shader were generated from our own code (written with the help of an AI coding assistant, Claude); no image-generation AI, no third-party assets.
License: see LICENSE.txt.
