# Animações e Combate dos Monstros

## Diagnóstico

Os GLBs do bestiário (`Imp.glb`, `Puglin.glb`) vêm **sem `AnimationPlayer`**.
Cada um possui um `Skeleton3D` com 55 ossos na nomenclatura do rig universal
(`pelvis`, `spine_02`, `hand_r`, `thigh_l`...), sem ossos de mindinho.

O kit de bestiário disponível em `C:\IA Local\Efeitos\Packs` contém **apenas
Imp e Puglin** (confirmado no `.zip` e na pasta `GLB (Godot-Unreal)`), e ambos já
estão importados em `assets/packs/bestiary/GLB/`. Não há outros monstros de
bestiário para adicionar. O terceiro tipo do mundo, o Crocodilo, é construído
proceduralmente (sem esqueleto).

## Dois caminhos de animação

### 1. `MonsterAnimator` (spawner de criaturas)

`world/creatures/monster_animator.gd` injeta UAL1/UAL2 no esqueleto do GLB:

- duplica apenas os clipes usados e remapeia as trilhas para o esqueleto real;
- escolhe o conjunto pela arma:
  - espada → `Sword_Regular_A` · adagas → `Sword_Regular_B`
  - clava/martelo/foice/tridente → `Sword_Heavy_Combo`
  - arco → `OverhandThrow` · manoplas → `Punch_Jab`
  - cajado/varinha → `Spell_Simple_Idle` / `Spell_Simple_Shoot`
- usa `UAL2` para os clipes de espada/arco e `UAL1` para punho/magia;
- estilo: ágil 1,25× · bruto 0,85× · pesado 0,75× · feral/arcano 1,0×.

Estados: `idle`, `walk`, `run`, `sprint`, `attack`, `cast`, `hit`, `death`.

### 2. `_anim` do `WorldMonster` (assentamentos e cânions)

`world/npc/world_monster.gd` monta um `AnimationPlayer` próprio (`M/...`) e tem
um ciclo de ataque completo: preparo, investida, janela de impacto, recuperação,
VFX/SFX e dano. O Crocodilo usa animação procedural das patas, cauda e mandíbula.

### 3. `MonsterWeapon` (arma na mão)

`world/creatures/monster_weapon.gd` prende o modelo KayKit à palma direita,
usando os mesmos perfis de empunhadura do `WeaponAttachment` do jogador. É
usado pelo `MonsterAnimator` e pelo `WorldMonster`.

Kits por variante:

| Criatura | Variante 1 | Variante 2 | Variante 3 |
|---|---|---|---|
| Imp | adagas / ágil | varinha / arcano | cajado / arcano |
| Puglin | clava / bruto | martelo / pesado | manoplas / bruto |

## Correções de combate

- **`Monster`**: a checagem usava `player.has_method("take_damage")`, mas o
  controlador do jogador não expõe esse método, então o golpe nunca era
  aplicado. Agora o dano vai direto ao `Fighter` do jogador
  (`receive_hit`), com fallback para `take_damage`.
- O ataque agora toca a animação mesmo se o alvo não tiver Fighter.
- **`WorldMonster`**: `bool(target_player.get("mounted"))` causava um erro de
  execução (`Nonexistent 'bool' constructor`) que interrompia o ciclo de ataque.
  Trocado por comparação direta com `true`.

## Testes

```
MONSTER ANIM OK (0 falha(s))
MONSTER DAMAGE OK (0 falha(s))
```

- `tools/test_monster_animation.tscn`: animações injetadas nos dois GLBs em
  três kits, ataque correto por arma, morte, renascimento, movimento real do
  osso `pelvis`, arma na mão e integração no `WorldMonster`.
- `tools/test_monster_damage.tscn`: `Monster` e `WorldMonster` tiram vida real
  do `Fighter` do jogador e tocam a animação de ataque.
- Cena principal inicia sem erros.

## Limitações

- As animações humanoides são aplicadas às proporções estilizadas das
  criaturas; a velocidade pode exigir ajuste por criatura.
- As hurtboxes dos monstros usam perfis das raças jogáveis.
- Os eventos de impacto ainda não estão ligados frame a frame às janelas de
  hitbox.
- O encaixe fino da arma na mão merece polimento visual.
