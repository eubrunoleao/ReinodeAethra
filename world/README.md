# Módulo `world` — Continente de Aethra

Base do MMORPG: 10 × 7 km (70 km²), seis biomas, streaming por chunks.

## Estrutura

```
world/
  world.tscn                 Cena do continente (script world_root.gd)
  world_root.gd              Orquestra mapa, streaming, água, cidades, HUD
  core/
    biome_def.gd             Recurso de bioma (geografia + paleta)
    world_config.gd          Configuração-mestre (tamanho, chunks, LOD)
    world_map.gd             Bake do mapa: biomas, relevo, rios, lago, vulcão
    chunk_manager.gd         Streaming, LOD por distância, vegetação
    waterways_builder.gd     Rios, lago e rio de magma
    spectator_camera.gd      Câmera livre para explorar
  player/
    player_controller.gd     Jogador em 3ª pessoa (movimento, salto, blink)
    player_profile.gd        Ficha: raça, classe, subclasse, nível, equipamento
    progression_data.gd      Catálogo de raças, classes, subclasses e bônus
    weapon_data.gd           Catálogo das 9 famílias de armas e afinidade racial
  ui/
    world_map_overlay.gd     Mapa-múndi (tecla M)
    player_panel.gd          Aba do jogador (tecla Q)
    pause_menu.gd            Menu de pausa (ESC): continuar, configurações, sair
    settings_menu.gd         Configurações: gráficos, controles, áudio e conta
    combat_hud.gd            HUD de PvP: vida, mana, postura, alvo e recargas
    combat_arc_gauge.gd      Arcos semicirculares de vida e mana do retrato
  terrain/
    terrain_chunk.gd         Malha por LOD + HeightMapShape3D + MultiMesh
  settlements/
    settlement_data.gd       Catálogo de 12 assentamentos
    house_factory.gd         Casas modulares a partir do kit medieval
    settlement_streamer.gd   Carrega/descarrega cidades + NPCs
  npc/
    wanderer.gd              NPC que perambula com animações UAL
  creatures/
    monster.gd               Monstro com Fighter, IA de perseguição e animações
    creature_spawner.gd      Spawn/despawn de criaturas por território
    monster_animator.gd      Injeta as animações UAL nos GLBs do bestiário
  combat/
    combat_data.gd           Armas, 40 habilidades, elementos e status
    combat_calculator.gd     Fórmulas de dano, crítico, mitigação e cura
    status_manager.gd        Status em tempo real (DoT, buffs, controle)
    ability_cast.gd          Execução de habilidades e hitboxes
    combat_controller.gd     Mana, recargas, combo e roubo de vida
    hitbox.gd                Varredura contínua e janela ativa
    hurtbox.gd               Cabeça, tronco e pernas por raça
    race_body_data.gd        Dimensões raciais reais
    combat_layers.gd         Camadas de colisão do combate
    fighter.gd               Vida, mana, postura, bloqueio e esquiva
    damage_system.gd         Fórmula central de dano
    level_scaling.gd         Curva de níveis com retornos decrescentes
    equipment_power.gd       Nota de equipamentos e compensação
    pvp_rules.gd             Regras por modo e normalização temporária
    pvp_session.gd           Autoridade do servidor, RPCs e latência
    weapon_manager.gd        Dois slots, troca com estados e RPC
    skill_manager.gd         Quatro habilidades ativas por arma
    vfx_manager.gd           VFX 3D por elemento, qualidade e pool
    target_lock.gd           Travamento de alvo opcional
    combat_input.gd          Teclas de combate do jogador
  shaders/
    toon_terrain.gdshader    Cel shading suave do terreno
    water_stylized.gdshader  Água pintada com espuma de margem
    magma.gdshader           Rio de magma com emissão animada
    sky_fantasy.gdshader     Céu pintado com sol e nuvens
```

## Como funciona

1. `WorldRoot._ready()` cria os seis `BiomeDef` e chama `WorldMap.bake()`.
2. O bake calcula, numa grade de 16 m, o bioma dominante, a altura e a cor
   pintada de cada amostra: relevo por bioma + cone vulcânico + máscara de
   ilha + lago + vales de rio. O resultado é salvo em cache (`user://`), com
   alturas, biomas e cores, carregando em milissegundos nas próximas vezes.
3. `ChunkManager` acompanha a câmera, enfileira chunks dentro de 1536 m,
   aplica LOD (32/16/8/4 segmentos) e descarrega além de 1792 m.
4. Cada `TerrainChunk` gera malha com cores pintadas por vértice, colisão
   `HeightMapShape3D` (só até 576 m, em resolução 16) e vegetação em
   `MultiMesh` (1 draw call por espécie).
5. `SettlementStreamer` monta cidades a menos de 700 m e as libera a 900 m.
   As peças do kit são compostas por `HouseFactory` e agrupadas em
   `MultiMesh`, com NPCs instanciados em fila (1 por frame).
6. `WaterwaysBuilder` gera rios, lago e magma a partir das splines do mapa.

## Otimizações

- Cache do mapa em disco (alturas + biomas + cores).
- Colisão apenas em chunks próximos, em resolução menor que a visual.
- Sombras só em chunks próximos; `gi_mode` desativado em vegetação e cidades.
- Vegetação por `MultiMesh` com densidade reduzida por LOD e alcance de 900 m.
- Casas e muralhas agrupadas em `MultiMesh` (poucas draw calls por cidade).
- Instanciação de NPCs amortizada entre frames.
- No máximo 2 assentamentos ativos ao mesmo tempo.
- `VisibilityRange` em malhas e instâncias de vegetação.

## Movimento do jogador

- WASD caminha; Shift corre; Alt faz trote; Ctrl esquiva (rolamento);
  Espaço salta (com coyote time e buffer de salto).
- Animações: Idle, Walk, Jog_Fwd, Sprint, Jump_Start, Jump, Jump_Land, Roll.
- NPCs alternam Idle, braços cruzados, conversa, lanterna e sentar.
- `Q` abre a ficha do jogador (atributos, classe, subclasse e equipamento);
  `M` abre o mapa-múndi; `ESC` abre o menu de pausa.
- O menu de pausa tem Continuar, Configurações (gráficos, controles com troca
  de teclas, áudio e conta) e Sair do Jogo. As teclas são ações do InputMap
  salvas em `user://settings.cfg` (autoload `Settings`).
- Gráficos são aplicados pelo autoload `Graphics` (presets Mínimo→Ultra,
  sombras, vegetação, partículas, diagnóstico F3). Conta e progresso ficam em
  `Account` (`user://profile.save`; Google via `config/account.json`).
  Detalhes em `docs/SETTINGS_SYSTEM.md`.

## Combate

- `CombatData` reúne as famílias de arma (espada, foice, manoplas, arco,
  cajado, varinha, tridente, adagas, clava e martelo), combos básicos, 40
  habilidades, onze escolas elementares e treze status.
- `CombatController` é o componente do ator: equipa a arma, paga mana,
  controla recargas, executa o combo e aplica roubo de vida.
- `AbilityCast` resolve cone, área, projétil, buff, cura e avanço, gera VFX com
  `SpellVFX` e entrega golpes a `Hitbox`.
- `Hitbox` faz varredura contínua entre frames e garante um acerto por ataque;
  `Hurtbox` representa cabeça, tronco e pernas com dano proporcional à raça.
- `Fighter` mantém vida, mana, postura, bloqueio direcional, esquiva com
  i-frames e status.
- `DamageSystem`, `LevelScaling`, `EquipmentPower` e `PvpRules` centralizam a
  fórmula de dano, a curva de níveis, a compensação por equipamentos e as
  regras de cada modo.
- `PvpSession` valida ataques no servidor: alcance, linha de visão, cadência,
  recarga, carimbo de tempo e compensação de latência.
- `docs/COMBAT_DESIGN.md` lista armas, habilidades e fórmulas;
  `docs/PVP_IMPLEMENTATION.md` detalha a arquitetura PvP, os testes e as
  pendências; `docs/COMBAT_ACTION_IMPLEMENTATION.md` cobre troca de armas,
  quatro habilidades, VFX, HUD e conflito de teclas.

## Ações de combate

- `WeaponManager`: dois slots equipados, troca com animação de guardar/sacar,
  bloqueio de trocas simultâneas, RPC e atualização automática das skills.
- `SkillManager`: exatamente quatro slots, recarga, mana e validação da arma.
- `CombatInput`: scroll escolhe slot 1/2; `1` e `2` trocam armas quando o
  modificador não está pressionado; `Alt+1..4` (configurável) usa habilidades.
- `VFXManager`: efeitos 3D reais, qualidade por preset e pool de instâncias.
- `CombatHUD`: retrato circular, arcos de vida/mana sem percentuais, dois slots
  de arma, quatro de habilidade, alvo travado e números de dano.

## Criaturas e monstros

- `CreatureSpawner` cria Imp/Puglin ao redor do jogador por território, com
  limite de 8 ativos e descarregamento por distância.
- `Monster` integra `Fighter` (vida, hurtbox, time 2), perseguição, ataque de
  contato, XP e morte.
- `MonsterAnimator` detecta que os GLBs do bestiário vêm sem `AnimationPlayer`,
  injeta as bibliotecas UAL no esqueleto de 55 ossos, remapeia as trilhas para
  idle, andar, correr, atacar, levar dano e morrer. A arma e o estilo da
  variante escolhem as animações (adagas, clava, varinha, martelo, cajado,
  manoplas...).
- `MonsterWeapon` prende o modelo KayKit da arma à mão, no `Monster` e no
  `WorldMonster`.
- `WorldMonster` usa o próprio `AnimationPlayer` (`M/...`) com ciclo de ataque,
  VFX e dano; o Crocodilo é animado proceduralmente.
- Ataques de `Monster` e `WorldMonster` aplicam dano no `Fighter` do jogador.

## Como executar

Abra `world/world.tscn` no Godot 4.7 ou defina-a como cena principal.
Controles: WASD, mouse (clique esquerdo para capturar), Shift corre, Ctrl rolamento,
Espaço salta.

## Expansão

- Combate: adicionar `CharacterBody3D` com estado e hitboxes nos NPCs.
- Missões: `SettlementData` já identifica cada assentamento por id.
- Multiplayer: `ChunkManager` é determinístico pelo seed; replicar apenas
  entidades dinâmicas e usar o mesmo `WorldMap` em todos os clientes.
- LOD de props: `VisibilityRange` já configurado nas instâncias.
