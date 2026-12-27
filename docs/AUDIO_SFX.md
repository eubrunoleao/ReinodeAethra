# Sonorização SFX — Reino de Aethra

Fonte: pacote **Kenney RPG Audio** + **Kenney Impact Sounds**
(`C:\IA Local\Efeitos\kenney_rpg-audio`), copiado para
`res://assets/audio/sfx/rpg/` e `res://assets/audio/sfx/impact/`.
Licença: `assets/audio/sfx/LICENSE_Kenney.txt` (CC0).

A trilha musical/ambiente procedural (`WorldAudio`) não foi alterada: este
documento cobre apenas os efeitos pontuais.

## Arquitetura

- Autoload **`Sfx`** (`scripts/sfx.gd`): catálogo lógico de ações, pool de
  players 2D/3D, variação aleatória de tom e barramento **SFX** (respeita os
  sliders de volume/silêncio das Configurações).
- Chamada: `Sfx.play("id", posição_3D_opcional, offset_db, pitch)`.
- Cliques de interface: qualquer `BaseButton` recebe o som automaticamente.

## RPG Audio → uso no jogo

| Som | Uso |
|---|---|
| `beltHandle1/2` | arreios da montaria, cinto |
| `bookOpen` / `bookClose` | abrir/fechar ficha, mapa, forja, diálogo |
| `bookFlip1-3` | virar página, aplicar livro, opções de diálogo |
| `bookPlace1-3` | marcar waypoint, aceitar contrato/caçada |
| `chop` | golpe pesado, montar fogueira |
| `cloth1-4` | punho, salto, dash, vela do barco, descanço |
| `clothBelt/2` | equipar item, montar |
| `creak1-3` | conjuração, casco do barco, fogueira |
| `doorOpen_1/2` | entrar em interiores, abrir baú |
| `doorClose_1-4` | sair de interiores |
| `drawKnife1-3` | sacar arma, golpe de adaga |
| `dropLeather` | desmontar, largar item |
| `footstep00-09` | passos genéricos (catálogo) |
| `handleCoins/2` | moedas, loot, pesca, compras/vendas |
| `handleSmallLeather/2` | pegar item, recolher linha |
| `knifeSlice/2` | golpe leve |
| `metalClick` | clique de interface, travar alvo |
| `metalLatch` | bloqueio com escudo, ferramenta |
| `metalPot1-3` | poções, cozinhar, forja |

## Impact Sounds → uso no jogo

| Família | Uso |
|---|---|
| `footstep_grass` | campo aberto |
| `footstep_concrete` | cidades medievais |
| `footstep_wood` | interiores, cidades rústicas/élficas |
| `footstep_snow` | território dos anões |
| `footstep_carpet` | reservado para interiores de taverna |
| `impactPunch_medium/heavy` | acerto em carne (leve/pesado) |
| `impactMetal_heavy/light/medium` | bloqueio, forja, quebra de guarda |
| `impactPlate_light/medium/heavy` | escudo / bloqueio |
| `impactGlass_light` | acerto mágico (gelo/luz), fisgada do peixe |
| `impactSoft_medium/heavy` | magia sem material, pouso, morte |
| `impactWood_light/medium/heavy` | ponte (dano/queda), acerto de fogo |
| `impactMining` | minerar veios |
| `impactPlank_medium` | ponte desabando |
| `impactBell_heavy` | subir de nível, evento mundial, arena, respawn |

Sons não citados permanecem catalogados no `Sfx` para novas ações.

## Onde cada sistema toca

- **Jogador** (`player_controller`): passos por material, salto, pouso, dash,
  montar/desmontar, engatar carroça.
- **Combate** (`fighter`, `combat_controller`, `weapon_manager`): golpes por
  família de arma, impacto por elemento, bloqueio, quebra de guarda, esquiva,
  morte, troca de arma.
- **Profissões** (`world_professions`): pesca (lançar/fisgar/puxar/escapar),
  mineração, forja (aprimorar/fundir/destilar).
- **Mundo**: interiores (portas e baú), barco/veleiro, balsa do lago,
  acampamento (montar/cozinhar/descansar), mercadores, rotas comerciais,
  arena, eventos mundiais, pontes destrutíveis, morte/respawn.
- **Interface**: ficha do jogador, inventário, personagem, pausa, mapa,
  mini-mapa e todos os botões.
