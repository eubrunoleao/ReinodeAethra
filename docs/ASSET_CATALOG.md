# Catálogo de Assets — Aethra

Levantamento integral dos packs em `C:\IA Local\Packs` (originais preservados,
somente leitura) e do que foi aproveitado no projeto Godot 4.7.

## Resumo por pack

| Pack | Conteúdo | Formato usado | Licença | Uso no projeto |
|---|---|---|---|---|
| Medieval Village MegaKit | 176 módulos (paredes, telhados, portas, janelas, escadas, props) | glTF + PNG | CC0 1.0 | Casas, praças e props das cidades |
| Stylized Nature MegaKit | Árvores, pinheiros, árvores retorcidas/mortas, rochas, grama, flores, fungos, samambaias | glTF + PNG | CC0 1.0 | Vegetação de todos os biomas |
| Ultimate Stylized Nature | 63 modelos (25 árvores, 10 árvores mortas, arbustos, rochas, flores, plantas) | glTF (35) + FBX (63) | CC0 1.0 | Complemento de vegetação (pinheiros, plantas) |
| Bestiary — Dungeon Monsters | Imp e Puglin, 3 variantes de cor | GLB + PNG | QAL v1.0 | Fauna/NPCs hostis da base |
| Characters — Fantasy Races | Elfos e orcs (M/F) | GLB | QAL v1.0 | Já usados nos personagens |
| Modular Character Outfits | Peasant e Ranger, 26 partes | glTF | CC0 1.0 | Já usados nos personagens |
| Universal Base Characters | Corpos base, cabelos, barba | GLB | QAL v1.0 | Já usados nos personagens |
| Universal Animation Library 1/2 | 43 + 43 animações | GLB | CC0 1.0 | Já usadas nos personagens |
| Reinos e Campos (Babylon) | Heightmap 1024², máscara de cobertura, POIs e splines do reino humano | PNG + JSON | sem licença explícita | Referência de relevo do bioma humano |
| Ultimate Animated Animals | 12 animais animados (Alpaca, Bull, Cow, Deer, Donkey, Fox, Horse, Horse_White, Husky, ShibaInu, Stag, Wolf) com 12–13 animações cada | glTF | CC0 1.0 | Cervos da fauna; demais animais disponíveis na biblioteca |

## Cópia no projeto (`res://assets/packs/`)

- `medieval_village/` — 176 glTF + Textures (BaseColor/Normal/ORM/Roughness, normais Godot) + licença.
- `nature_stylized/` — glTF + Textures + licença.
- `nature_ultimate/` — glTF + FBX + Textures + licença.
- `bestiary/` — GLB (Imp, Puglin) + Textures + licença.
- `human_realm/` — heightmap 16/8-bit, máscara de cobertura, config JSON.
- `characters_fantasy_races/`, `modular_outfits/`, `universal_base_characters/`, `animations/` — já existentes.
- `ultimate_animals/` — 12 glTF animados + Preview + licença (CC0). Importados apenas os glTF; OBJ/FBX/Blend do pack original não foram copiados por serem redundantes.

## Personagens oficiais (referência visual)

12 cenas em `res://characters/<raca>/<raca>_<genero>.tscn`, todas
`CharacterBody3D` com rig universal de 65 ossos e as bibliotecas UAL1/UAL2:

| Raça | Escala / traço | Origem |
|---|---|---|
| Humano | 1.0, cabelo | Universal Base |
| Elfo | 1.0, sem chifres | Fantasy Races |
| Anão | 0.72 vertical, barba (M) | Universal Base |
| Orc | 1.05–1.08 | Fantasy Races |
| Draconiano | 1.08, chifres élficos, tom vermelho | Universal Base |
| Sombrio | pele violeta, roupa azul-escura | Universal Base |

## Critérios de compatibilidade

- Todos os packs são **estilizados** (low-poly hand-painted) — nenhum modelo
  realista foi misturado.
- glTF/GLB têm prioridade (importação nativa); FBX entra apenas para os
  modelos ausentes do glTF (pinheiros, rochas e plantas do Ultimate Nature).
- Texturas de normal do kit medieval vindas de `Normals Godot-Unity/` (Y+).

## Licenças

CC0 1.0 para natureza, kit medieval e roupas; Quaternius Asset License (QAL)
v1.0 para personagens, base characters, bestiário e animações (uso livre em
jogos, sem revenda dos assets isolados). Textos em cada pasta `assets/packs/`.
