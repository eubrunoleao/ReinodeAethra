# Reino de Aethra

MMORPG 3D de fantasia estilizada - Mundo contínuo de 60 km²

## Visão Geral

**Reino de Aethra** é um RPG de mundo aberto em desenvolvimento usando **Godot 4.7**, com foco em:

- **Mundo contínuo de 60 km²** com streaming de chunks (512m × 512m)
- **6 territórios/biomas únicos** com transições naturais
- **Estilo visual**: Fantasia 3D Estilizada (hand-painted PBR, cel-shading suave)
- **Multiplayer cooperativo** para até 4 jogadores (Nakama backend)
- **Plataforma**: Desktop nativo (Windows, Linux, macOS)

## Os Seis Territórios

| ID | Território | Raça | Bioma | Características |
|----|------------|------|-------|-----------------|
| 0 | **Asmeridios** | Humanos | Planícies/Planaltos | Cidades medievais, castelo, estradas pavimentadas |
| 1 | **Elysiania** | Elfos | Floresta Sagrada | Árvores gigantes, casas nas árvores, bioluminescência |
| 2 | **Eldros** | Anões | Montanhas Geladas | Cidadelas subterrâneas, forjas, elevadores a vapor |
| 3 | **Oritio** | Orcs | Pântano Costeiro | Palafitas, água lodosa, manguezais, cipós |
| 4 | **Ragnar** | Draconianos | Vulcão Ativo | Terraços de basalto, canais de magma, forjas vulcânicas |
| 5 | **Samodyr** | Sombrios | Floresta Morta | Árvores retorcidas, corrupção roxa, atmosfera sobrenatural |

## Arquitetura Técnica

### Sistema de Mundo
- **Chunk Streaming**: 512m × 512m chunks, raio de carregamento 2 chunks (9 ativos)
- **Terreno Híbrido**: Macro heightmap (2K) + detail heightmap por chunk (512px)
- **Vegetação**: GPU Instancing via MultiMeshInstance3D + Compute Culling (Godot 4.3+)
- **LODs**: Mesh → Simplified Mesh → Billboard por distância

### Render Pipeline (Forward+ / Clustered)
- **Terreno**: Triplanar mapping + 4-layer splatmap + tessellation
- **SDFGI**: Real-time (64³ probes) com fallback baked
- **Volumetric Fog**: Froxel 128³ com temporal reprojection
- **Post-Process**: Bloom, SSAO/GTAO, SSR, Motion Blur, ACES Tonemapping

### Sistemas de Gameplay
- **PlayerData**: Stats, atributos, progressão, skills, efeitos
- **InventorySystem**: 40 slots, equipamento (11 slots), containers, ouro
- **QuestSystem**: Missões com objetivos (matar, coletar, falar, entregar), recompensas
- **CombatSystem**: Dano físico/mágico, critico, esquiva, bloqueio, status effects
- **DialogueSystem**: Árvores de diálogo com escolhas, eventos, integração quests/itens

### Multiplayer (Coop 4 jogadores)
- **Backend**: Nakama (WebSocket, authoritative)
- **Replication**: Interest management por chunk
- **Prediction**: Client-side movement + server reconciliation
- **Storage**: Save cross-device, leaderboards, achievements

## Estrutura do Projeto

```
reino-de-aethra/
├── assets/
│   ├── art/              # Concept art, textures, models (Git LFS)
│   ├── shaders/          # Ubershaders (terrain, vegetation, character, etc.)
│   └── data/             # Quest DB, items, NPCs, spawn tables
├── config/
│   └── world_config.tres # Configuração global do mundo
├── environments/         # WorldEnvironment, Sky materials
├── scenes/
│   ├── world/            # MainWorld.tscn, ChunkTemplate.tscn
│   ├── entities/         # Player.tscn, inimigos, NPCs
│   └── ui/               # HUD, menus, widgets
├── scripts/
│   ├── core/             # Autoloads (GameManager, EventBus, etc.)
│   ├── systems/          # Gameplay systems (Inventory, Quest, Combat)
│   ├── world/            # World systems (Terrain, ChunkStreamer, Biome)
│   ├── entities/         # Player, NPC, Enemy base classes
│   └── networking/       # Nakama client, replication, prediction
├── tools/                # Editor scripts (world gen, baking, validation)
├── project.godot
├── export_presets.cfg
└── .gitignore / .gitattributes
```

## Como Executar

### Pré-requisitos
- **Godot 4.7** (ou 4.7.x stable)
- **Git LFS** instalado (`git lfs install`)
- **Nakama Server** (opcional, para multiplayer)

### Passos

1. **Clonar com LFS**:
   ```bash
   git clone https://github.com/eubrunoleao/ReinodeAethra.git
   cd ReinodeAethra
   git lfs pull
   ```

2. **Abrir no Godot**:
   - Abrir Godot 4.7
   - Importar projeto selecionando `project.godot`
   - Aguardar importação de assets (pode demorar na primeira vez)

3. **Executar**:
   - Cena principal: `res://scenes/world/MainWorld.tscn`
   - Pressione **F5** para rodar

### Teclas de Debug (modo teste)
- **F1**: Info de debug do WorldManager
- **F2**: Toggle wireframe
- **F3**: Info do ChunkStreamer
- **F5**: Executar testes completos (GameInitializer)
- **F6**: Testar terrain sampling
- **F7**: Testar chunk streaming
- **F8**: Salvar jogo (slot 1)
- **F9**: Carregar jogo (slot 1)

## Configuração do Nakama (Multiplayer)

```bash
# Docker
docker run --name nakama \
  -p 7350:7350 -p 7351:7351 \
  heroiclabs/nakama:3.21.0 \
  nakama --database.address postgres:5432
```

Ou usar Nakama Cloud (heroiclabs.com).

## Pipeline de Assets

```
Blender (.blend) → Substance Painter (.spsm) → Export .glb + .tres → Godot
```

- **Texturas**: Atlas 4K/8K por bioma, BC7 compression
- **Modelos**: LOD0 (4.5k tris player), LOD1, LOD2, Billboard
- **Shaders**: Ubershaders mestres com parâmetros por bioma/espécie

## Roadmap

- [x] **Fase 0**: Fundação - Estrutura, autoloads, sistemas base
- [ ] **Fase 1**: Protótipo Mundo - Terrain, Streaming, Vegetação, Asmeridios blockout
- [ ] **Fase 2**: 6 Territórios Blockout - Todas as regiões navegáveis
- [ ] **Fase 3**: Art Pass - Kits arquitetônicos, vegetação heroica, masmorras, chefes
- [ ] **Fase 4**: Gameplay + Coop - Combate, skills, crafting, multiplayer Nakama
- [ ] **Fase 5**: Polish + Release - Otimização, localização, builds Steam/itch.io

## Licença

Proprietário - Todos os direitos reservados.

## Contato

- **Desenvolvedor**: Bruno Leão
- **GitHub**: https://github.com/eubrunoleao/ReinodeAethra
- **Engine**: Godot 4.7