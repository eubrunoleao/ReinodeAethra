class_name CombatLayers
extends RefCounted
## Camadas de colisão do combate. Mantém hitbox, hurtbox e corpos separados
## para que consultas físicas não testem o mundo inteiro.

const WORLD := 1
const PLAYER_BODY := 1 << 1
const ENEMY_BODY := 1 << 2
const HITBOX := 1 << 3
const HURTBOX := 1 << 4
const PROJECTILE := 1 << 5
const INTERACTABLE := 1 << 6

## Máscara usada por golpes corpo a corpo: só hurtboxes.
static func hurtbox_mask() -> int:
	return HURTBOX

## Máscara usada por projéteis: mundo + hurtboxes + corpos.
static func projectile_mask() -> int:
	return WORLD | PLAYER_BODY | ENEMY_BODY | HURTBOX
