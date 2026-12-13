# Animações dos Monstros

## Diagnóstico

Os GLBs do bestiário (`Imp.glb`, `Puglin.glb`) vêm **sem `AnimationPlayer`**.
Cada um possui um `Skeleton3D` com 55 ossos usando a nomenclatura padrão:

```
root, pelvis, spine_01..03, neck_01, Head,
clavicle_l/r, upperarm_l/r, lowerarm_l/r, hand_l/r,
index_/middle_/ring_/thumb_ (sem ossos de mindinho),
thigh_l/r, calf_l/r, foot_l/r, ball_l/r
```

As animações UAL usam o mesmo caminho de trilha (`Armature/Skeleton3D:osso`)
e os mesmos nomes de ossos, então a biblioteca universal é reaproveitada sem
criar um rig paralelo.

## Solução

`world/creatures/monster_animator.gd`:

1. localiza o `Skeleton3D`;
2. cria um `AnimationPlayer` sob o modelo;
3. carrega `UAL1.res`/`UAL2.res`;
4. **duplica** apenas as animações necessárias (a biblioteca original não é
   alterada);
5. remapeia cada trilha para o caminho real do esqueleto do monstro;
6. define loop para locomoção e disparo único para ataque/conjuração/dano/morte;
7. prende o modelo KayKit da arma à palma da mão direita.

Estados: `idle`, `walk`, `run`, `sprint`, `attack`, `cast`, `hit`, `death`.

## Estilo por arma

A arma equipada escolhe o conjunto de animações. O estilo ajusta a velocidade
(`ágil` 1,25×, `bruto` 0,85×, `pesado` 0,75×, `feral`/`arcano` 1,0×).

| Família da arma | Idle | Ataque | Exemplo |
|---|---|---|---|
| `lamina` | Sword_Idle | Sword_Regular_A | Espada |
| `lamina_pesada` | Sword_Idle | Sword_Heavy_Combo | Foice |
| `punho` | Idle | Punch_Jab | Manoplas |
| `distancia` | Sword_Idle | OverhandThrow | Arco |
| `magia_pesada` / `magia_leve` | Spell_Simple_Idle | Spell_Simple_Shoot | Cajado, Varinha |
| `haste` | Sword_Idle | Sword_Heavy_Combo | Tridente |
| `lamina_dupla` | Sword_Idle | Sword_Regular_B | Adagas |
| `impacto` / `impacto_pesado` | Sword_Idle | Sword_Heavy_Combo | Clava, Martelo |

As animações de ataque vêm da biblioteca certa: `Sword_Regular_*`,
`Sword_Heavy_Combo` e `OverhandThrow` estão em `UAL2`; `Punch_Jab` e `Spell_*`
em `UAL1`.

## Quem recebe

- **`WorldMonster`** (monstros vivos dos territórios): a variante define o kit.
  - Imp 1 → adagas/ágil · Imp 2 → varinha/arcano · Imp 3 → cajado/arcano
  - Puglin 1 → clava/bruto · Puglin 2 → martelo/pesado · Puglin 3 → manoplas/bruto
- **`Monster`** (spawner de criaturas ao redor do jogador): Diabrete com
  adagas/ágil e Puglin com clava/bruto.
- Ataque, dano recebido, morte e renascimento disparam as animações; a
  locomoção acompanha a velocidade real. O modelo da arma acompanha a mão
  a cada quadro.

## Teste

`tools/test_monster_animation.tscn`:

```
MONSTER ANIM OK (0 falha(s))
```

Valida nos dois GLBs e em três kits (adagas, clava, varinha): animações
injetadas, idle, walk, ataque correto por arma, morte, renascimento, movimento
real do osso `pelvis`, modelo de arma presente e integração no `WorldMonster`.

No mundo principal: monstros ativos com `Animator`, arma na mão e
`MON/idle` durante a patrulha.

`tools/monster_showcase.tscn` é a vitrine de QA visual (câmera e luz próprias).

## Limitações

- As animações são humanoides UAL aplicadas às proporções estilizadas das
  criaturas; a velocidade pode exigir ajuste por criatura.
- Não há clipes exclusivos por monstro.
- As hurtboxes dos monstros ainda usam perfis das seis raças jogáveis.
- Os eventos de impacto das animações ainda não estão ligados às janelas de
  hitbox.
- O encaixe fino da arma na mão por variante ainda merece polimento visual.
