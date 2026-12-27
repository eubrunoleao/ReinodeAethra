# Aethra — Design do Continente

> Direção de arte: **Stylized Fantasy 3D** — Hand-Painted PBR + Soft Cel Shading.
> Motor: Godot 4.7.2 (Forward+). Dataset: 10 × 7 km = 70 km².

## 1. Mapa-mestre

```
        z = -3500 (norte)
   +--------------------------------------------------+
   |  MONTANHAS DOS ANÕES        FLORESTA SAGRADA      |
   |  (12 km²)  fortalezas       DOS ELFOS (13 km²)    |
   |  minas, pontes              árvores gigantes      |
   |                                                  |
   |   PÂNTANO DOS ORCS     LAGO CENTRAL    FLORESTA  |
   |   (11 km²)             (Aethra)         SOMBRIA   |
   |   vilarejos submersos                  (12 km²)   |
   |                                                  |
   |   PLANÍCIES HUMANAS          TERRAS DRACÔNICAS    |
   |   (10 km²) cidade principal  (12 km²) vulcão      |
   |                              + rio de magma      |
   +--------------------------------------------------+
        z = +3500 (sul)

        x = -5000 (oeste)                   x = +5000 (leste)
```

Coordenadas de mundo em metros. O continente é cercado por oceano; rios nascen
nas montanhas anãs, cruzam o continente e deságuam no mar. Um lago central
(Aethra) conecta os territórios.

### Âncoras de bioma (centro aproximado)

| Bioma | Centro (x, z) | Área alvo | Elevação base | Papel geográfico |
|---|---|---|---|---|
| Humanos | (-3200, 1400) | 10 km² | 20 m | planícies, estradas, capital |
| Dracônicos | (2900, 1900) | 12 km² | 40 m | costa vulcânica sudeste |
| Orcs | (-3000, -1200) | 11 km² | 4 m | pântano sudoeste, subsidente |
| Elfos | (-600, -2200) | 13 km² | 60 m | floresta sagrada norte-oeste |
| Anões | (1900, -2300) | 12 km² | 320 m | cordilheira nordeste |
| Sombrios | (3300, -1200) | 12 km² | 35 m | floresta morta leste |

Transições: vales, rios e gargalos de montanha entre territórios; o lago
central funciona como eixo de navegação e encontro.

## 2. Paletas por bioma

| Bioma | Céu / luz | Primária | Secundária | Destaque |
|---|---|---|---|---|
| Humanos | azul-claro, sol 6200 K | trigo `#d9b45a` | oliva `#7fa24e` | telha `#b45a3c` |
| Dracônicos | laranja vulcânico | basalto `#3b2b2b` | cinza-rosado `#8a5a4a` | magma `#ff7a2a` |
| Orcs | verde amarelado, névoa | musgo `#4e6b33` | água `#2c4a3a` | madeira `#6b4e2e` |
| Elfos | azul-esverdeado | verde esmeralda `#3f8f5a` | casca `#6a5a3e` | magia `#6fe3c8` |
| Anões | azul frio, poeira | granito `#6b6f78` | ferro `#4a4e57` | forja `#ffb347` |
| Sombrios | violeta crepuscular | roxo `#4a2f5e` | cinza `#3a3340` | cristal `#b06fe3` |

A linguagem comum: saturação média-alta, sombras frias, rim light quente,
materiais pintados à mão com pinceladas visíveis e contorno suave.

## 3. Relevo

- **Altura** = base do bioma + ruído fBm (6 octaves) modulado por máscara de
  montanha (Anões), cone vulcânico (Dracônicos), bacia (Orcs) e platôs (Elfos).
- **Rios**: escoamento descendente a partir de nascentes nas montanhas anãs até
  o mar; vales em V esculpidos ao longo das splines.
- **Lago central**: nível d'água único (z = 0 m) com margens suaves.
- **Rio de magma**: spline do cone vulcânico ao oceano sudeste, corre em canal
  elevado e brilha com emissão animada.
- **Oceano**: plano único de água estilizada com espuma nas margens.

## 4. Arquitetura técnica

```
world/
  core/        WorldConfig, BiomeDef, WorldMap, ChunkManager, WorldRoot
  terrain/     TerrainGenerator, TerrainChunk (HeightMapShape3D)
  scatter/     ScatterField (MultiMesh, LOD, por bioma)
  settlements/ SettlementBuilder + dados de cidades/vilarejos
  npc/         NpcSpawner, Wanderer
  shaders/     toon_light, terrain_toon, water_stylized, foliage_toon, magma, sombrio
  data/        biome_defs.tres, settlements.json
```

- **Chunks**: 128 m; raio de visão 1536 m; 4 níveis de LOD; geração orçamentada
  em `WorkerThreadPool`; descarregamento por distância.
- **LOD**: malha do terreno por LOD; instâncias com `VisibilityRange`;
  MultiMesh para vegetação por camada de distância.
- **Occlusion culling**: `OccluderInstance3D` nos blocos de cidade/fortaleza,
  ativado no WorldEnvironment.
- **Colisão**: `HeightMapShape3D` por chunk de terreno; colisores convexos
  simplificados apenas onde o jogador alcança.
- **Memória**: caches LRU de malhas; texturas compartilhadas; instancing.

## 5. Entrega desta base

1. Continente completo de 70 km² gerado por chunks com seis biomas.
2. Seis assentamentos principais + vilarejos, montados com os kits reais.
3. Distribuição de NPCs das seis raças nas cidades.
4. Shaders de cel shading, terreno, água, folhagem e magma.
5. Documentação de assets, design e expansão.
