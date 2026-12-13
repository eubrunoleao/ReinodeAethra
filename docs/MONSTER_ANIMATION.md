# Animações dos Monstros Comuns

## Diagnóstico

Os GLBs do bestiário (`Imp.glb`, `Puglin.glb`) vêm **sem `AnimationPlayer`**.
Cada um possui um `Skeleton3D` com 55 ossos usando a nomenclatura padrão:

```
root, pelvis, spine_01..03, neck_01, Head,
clavicle_l/r, upperarm_l/r, lowerarm_l/r, hand_l/r,
thigh_l/r, calf_l/r, foot_l/r, ball_l/r
```

As animações UAL usam exatamente o mesmo caminho de trilha
(`Armature/Skeleton3D:osso`) e os mesmos nomes de ossos. Isso permite
reaproveitar a biblioteca universal sem criar um rig paralelo.

## Solução

`world/creatures/monster_animator.gd`:

1. localiza o `Skeleton3D`;
2. cria um `AnimationPlayer` sob o modelo;
3. carrega `UAL1.res`/`UAL2.res`;
4. **duplica** apenas as animações necessárias (a biblioteca original não é
   alterada);
5. remapeia cada trilha para o caminho real do esqueleto do monstro;
6. define loop para locomoção e um disparo para ataque/dano/morte;
7. injeta a biblioteca como `MON`.

Estados: `idle`, `walk`, `run`, `sprint`, `attack`, `cast`, `hit`, `death`.

| Estado | Animação UAL |
|---|---|
| idle | Idle |
| walk | Walk |
| run | Jog_Fwd |
| sprint | Sprint |
| attack | Punch_Jab |
| cast | Spell_Simple_Shoot |
| hit | Hit_Chest |
| death | Death01 |

A velocidade da animação de locomoção acompanha a velocidade real do monstro.

## Integração

- `monster.gd`: cria o animador, atualiza locomoção, dispara ataque, dano e
  morte. A morte espera 2 s antes de remover o corpo.
- `creature_spawner.gd`: os mobs ao redor do jogador usam `max_health` própria
  e agora carregam o animador.
- `settlement_streamer.gd`: monstros ambientais dos assentamentos recebem o
  animador em idle.
- `world_root.gd`: `Criaturas` é montado junto ao mundo.

## Teste

`tools/test_monster_animation.tscn`:

```
MONSTER ANIM OK (0 falha(s))
```

Valida, nos dois GLBs: animações injetadas, idle, walk, ataque, morte e
movimento real do osso `pelvis`.

No mundo principal, um spawn forçado produziu:

```
monstros ativos: 2
Animator presente: true
animação atual: MON/idle
```

## Limitações

- As animações são humanoides UAL aplicadas às proporções das criaturas; o
  resultado é estilizado e pode exigir ajuste de velocidade por criatura.
- Não há clipes exclusivos por monstro.
- As hurtboxes dos monstros ainda usam perfis das seis raças jogáveis; um
  perfil próprio de criatura é uma evolução pendente.
- Os eventos de impacto das animações ainda não estão ligados às janelas de
  hitbox.
