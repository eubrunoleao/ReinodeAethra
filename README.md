# Aethra — Base do MMORPG 3D

Continente de fantasia estilizada de 70 km² em Godot 4.7, com seis biomas,
streaming por chunks e personagens das seis raças já integrados.

## Rodar

Abra o projeto no Godot 4.7 e pressione F5 (cena principal: `world/world.tscn`).

- Jogador em 3ª pessoa: WASD, Shift corre, Espaço salta, clique esquerdo captura o mouse.
- ESC abre o menu de pausa (continuar, configurações, sair do jogo).
- `Q` abre a ficha do jogador; `M` abre o mapa-múndi.
- HUD mostra bioma, coordenadas, chunks carregados e assentamentos ativos.

A galeria de personagens continua disponível em `scenes/character_gallery.tscn`.

## O que já existe

- Mapa-mestre determinístico de 10 × 7 km com seis biomas (ver `docs/WORLD_DESIGN.md`).
- Terreno por chunks de 128 m, LOD em 4 níveis, orçamento de geração por frame,
  descarregamento por distância e colisão `HeightMapShape3D`.
- Vegetação por bioma em `MultiMesh` (1 draw call por espécie).
- 12 assentamentos (6 capitais + 6 vilarejos) montados com o kit medieval real,
  carregados por proximidade, com NPCs animados das seis raças.
- Rios, lago central, rio de magma, oceano e materiais estilizados
  (cel shading, água pintada, céu pintado).
- Catálogo de famílias de armas (espada, foice, manoplas, arco, cajado,
  varinha, tridente, adagas, clava e martelo) com afinidade por raça e
  seletor na ficha do jogador (ver `docs/WEAPONS_DESIGN.md`).
- Combate PvP de ação em terceira pessoa: hitboxes por arma, hurtboxes por
  raça, bloqueio, esquiva, postura, troca entre duas armas, quatro habilidades
  ativas, curva de níveis e autoridade do servidor
  (ver `docs/PVP_IMPLEMENTATION.md`).
- Cache do mapa em `user://` para inicialização instantânea após a primeira execução.

## Estrutura

```
world/            mundo e sistemas de streaming (ver world/README.md)
characters/       12 personagens jogáveis das 6 raças
docs/             design do mundo e catálogo de assets
assets/packs/     packs originais copiados (originais preservados em C:\IA Local\Packs)
tools/            utilitários de build/preparo
```

## Documentação

- `docs/WORLD_DESIGN.md` — geografia, biomas, paletas e arquitetura.
- `docs/COMBAT_DESIGN.md` — armas, ataques, magias, fórmulas e integração.
- `docs/PVP_IMPLEMENTATION.md` — arquitetura PvP, hitboxes, balanceamento e testes.
- `docs/COMBAT_ACTION_IMPLEMENTATION.md` — troca de armas, quatro habilidades, VFX e HUD.
- `docs/MONSTER_ANIMATION.md` — animações UAL injetadas nos monstros do bestiário.
- `docs/ASSET_CATALOG.md` — catálogo integral dos packs e do que foi usado.
- `docs/SETTINGS_SYSTEM.md` — configurações (gráficos, áudio, conta Google e salvamento).
- `world/README.md` e `characters/README.md` — módulos.

## Próximos sistemas

Combate, missões, progressão, inventário, multiplayer e editor de mundo são os
próximos módulos previstos sobre esta base.
