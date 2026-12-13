# Personagens e Animacoes — Aethra

12 personagens jogaveis: 6 racas x masculino/feminino. Foram montados dentro do
projeto Godot a partir dos packs em `C:\IA Local\Packs`, copiados para
`res://assets/packs/`.

## Racas

| Raca | Masculino | Feminino | Modelo de origem | Ajustes |
|---|---|---|---|---|
| Humano | `characters/humano/humano_masculino.tscn` | `characters/humano/humano_feminino.tscn` | Universal Base Characters | cabelo |
| Elfo | `characters/elfo/elfo_masculino.tscn` | `characters/elfo/elfo_feminino.tscn` | Fantasy Races Kit (Elf_Male / Elf_Female) | sem chifres |
| Anao | `characters/anao/anao_masculino.tscn` | `characters/anao/anao_feminino.tscn` | Universal Base Characters | escala 0.72 vertical, tom terroso; barba no masculino |
| Orc | `characters/orc/orc_masculino.tscn` | `characters/orc/orc_feminino.tscn` | Fantasy Races Kit (Orc_Male / Orc_Female) | escala 1.05-1.08 |
| Draconiano | `characters/draconiano/draconiano_masculino.tscn` | `characters/draconiano/draconiano_feminino.tscn` | Universal Base Characters | escala 1.08, tom vermelho, chifres, cabelo |
| Sombrio | `characters/sombrio/sombrio_masculino.tscn` | `characters/sombrio/sombrio_feminino.tscn` | Universal Base Characters | pele violeta escura, roupa camponesa em azul-escuro, cabelo |

Todas as cenas sao `CharacterBody3D` com:

- `Modelo` (malha + esqueleto de 65 ossos do rig universal Quaternius);
- `Colisao` (CapsuleShape3D dimensionada pela escala da raca);
- `AnimationPlayer` com as bibliotecas `UAL1`, `UAL2`, `UAL1_RM` e `UAL2_RM`
  e idle automatico (`UAL1/Idle`);
- metadados `raca`, `genero`, `modelo_origem` e `animacoes`.

### Cabelos

Cabelos do pack Universal Base Characters:

- Humano masculino: Simple Parted; feminino: Long;
- Anao masculino: Buzzed + barba; feminino: Buns;
- Draconiano masculino: Buzzed; feminino: Buzzed Female;
- Sombrio masculino: Simple Parted; feminino: Long.

Elfos e orcs mantem o cabelo que ja vem nos modelos do Fantasy Races Kit.

### Roupas dos sombrios

Os sombrios usam a roupa camponesa modular (`Male_Peasant` / `Female_Peasant`)
com a cor difusa trocada por azul-escuro (`Color(0.06, 0.08, 0.25)`) mantendo o
normal map, sobre a pele violeta escura. Para outra cor de destaque, altere
`COR_SOMBRIO_ROUPA` em `tools/build_characters.gd` e rode o build novamente.

## Animacoes

Quatro bibliotecas universais foram extraidas dos GLB e salvas como recursos
reutilizaveis:

- `res://animations/UAL1.res` — 43 animacoes;
- `res://animations/UAL2.res` — 43 animacoes;
- `res://animations/UAL1_RM.res` — as mesmas 43 de UAL1 com *root motion*;
- `res://animations/UAL2_RM.res` — as mesmas 43 de UAL2 com *root motion*.

Como todas compartilham exatamente o mesmo esqueleto de 65 ossos, funcionam em
qualquer raca. Para tocar em codigo:

```gdscript
$AnimationPlayer.play("UAL1/Jog_Fwd")
$AnimationPlayer.play("UAL2/Melee_Hook")
```

A galeria alterna automaticamente as animacoes a cada 5 segundos e mostra o nome
da animacao em execucao sobre cada personagem. A logica esta em
`res://scripts/animation_showcase.gd`.

### Lista de animacoes

**UAL1 (e UAL1_RM):** A_TPose, Crouch_Fwd, Crouch_Idle, Dance, Death01, Driving,
Fixing_Kneeling, Hit_Chest, Hit_Head, Idle, Idle_Talking, Idle_Torch, Interact,
Jog_Fwd, Jump, Jump_Land, Jump_Start, PickUp_Table, Pistol_Aim_Down,
Pistol_Aim_Neutral, Pistol_Aim_Up, Pistol_Idle, Pistol_Reload, Pistol_Shoot, Punch_Cross,
Punch_Jab, Push, Roll, Sitting_Enter, Sitting_Exit, Sitting_Idle, Sitting_Talking,
Spell_Simple_Enter, Spell_Simple_Exit, Spell_Simple_Idle, Spell_Simple_Shoot, Sprint,
Swim_Fwd, Swim_Idle, Sword_Attack, Sword_Idle, Walk, Walk_Formal.

**UAL2 (e UAL2_RM):** A_TPose, Chest_Open, ClimbUp_1m, Consume, Farm_Harvest,
Farm_PlantSeed, Farm_Watering, Hit_Knockback, Idle_FoldArms, Idle_Lantern, Idle_No,
Idle_Rail, Idle_Rail_Call, Idle_Shield, Idle_Shield_Break, Idle_TalkingPhone,
LayToIdle, Melee_Hook, Melee_Hook_Rec, NinjaJump_Idle, NinjaJump_Land,
NinjaJump_Start, OverhandThrow, Shield_Dash, Shield_OneShot, Slide, Slide_Exit,
Slide_Start, Sword_Block, Sword_Dash, Sword_Heavy_Combo, Sword_Regular_A,
Sword_Regular_A_Rec, Sword_Regular_B, Sword_Regular_B_Rec, Sword_Regular_C,
Sword_Regular_Combo, TreeChopping, Walk_Carry, Yes, Zombie_Idle, Zombie_Scratch,
Zombie_Walk_Fwd.

## Galeria

`res://scenes/character_gallery.tscn` e a cena principal do projeto: 6 colunas
(uma raca por coluna) x 2 linhas (masculino na frente, feminino atras), com
etiquetas e animacoes alternando. Rode com F5 ou pelo editor.

## Packs de personagem usados

- `Universal Base Characters` — corpos base, texturas, cabelos e barba;
- `Characters - Fantasy Races Kit` — elfos e orcs;
- `Modular Character Outfits - Fantasy` — roupas modulares;
- `Universal Animation Library` e `Universal Animation Library 2` — animacoes.

## Reconstruir

`tools/build_characters.gd` regenera bibliotecas, as 12 cenas e a galeria. Rode
com o Godot em modo headless:

```
godot --headless --path "C:\IA Local\Projeto Definitivo RPG" --script res://tools/build_characters.gd
```

## Licencas

- Personagens e roupas: Quaternius Asset License (QAL) v1.0. Uso livre em
  jogos pessoais, educacionais e comerciais, sem obrigacao de credito; proibido
  revender/redistribuir os assets isoladamente. Texto completo em
  `res://assets/packs/characters_fantasy_races/License_Standard.txt`.
- Animacoes: CC0 1.0 (dominio publico), em
  `res://assets/packs/animations/universal_animation_library/README.txt`.
