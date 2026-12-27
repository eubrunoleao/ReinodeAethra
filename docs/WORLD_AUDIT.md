# Registro de Intervenções do Mundo

Operação de reconstrução/correção do mundo de Aethra (Godot 4.7.2).

## Territórios oficiais

| Território | Raça | Identidade |
|---|---|---|
| Asmeridios | Humanos | Planícies e planaltos civilizados, cidade e castelo, estradas |
| Elysiania | Elfos | Floresta sagrada, árvores gigantes, construções integradas |
| Eldros | Anões | Fortalezas, cavernas, montanhas |
| Oritio | Orcs | Pântano úmido, lama, algas, palafitas |
| Ragnar | Dracônicos | Encostas vulcânicas, magma até o mar |
| Samodyr | Sombrios | Floresta morta e corrompida, energia roxa |

## Intervenções realizadas

| # | Local | Problema | Causa | Solução | Validação |
|---|---|---|---|---|---|
| 1 | Muralha de Asmeridios | Segmentos flutuando; portões bloqueados | Módulos posicionados com altura fixa e colisão única | Muralha quadrada com 4 portões, arcos duplos, torres de portão, passadiço, ameias; cada módulo segue a altura do terreno; colisão com vão real | Execução + auditoria |
| 2 | Praças | Piso flutuando/enterrado | Piso em altura fixa | Cada tile é assentado na altura do terreno | Execução |
| 3 | Todos os assentamentos | Estruturas enterradas/flutuando | Platô parcial (raio × 0,55) | Platô integral (raio × 1,05) com transição suave | Auditoria |
| 4 | Torres de canto | Torres uma parede acima do chão | Altura tratada como base, mas `place()` alinha pelo centro do AABB | Correção para centro do AABB (h × 0,5 / h × 1,5) | Auditoria |
| 5 | NPCs | Personagens caindo sob o terreno | Spawn a 0,4 m da altura amostrada (colisão do chunk é mais grossa) | Spawn a 2,5 m + rede de segurança que devolve ao lar | Auditoria |
| 6 | Colisões de cidade | Um `StaticBody3D` por objeto | Simplicidade inicial | Um único corpo por assentamento com várias formas filhas | Execução |
| 7 | Casas | Parede invisível na porta | Caixa única envolvendo a casa | Paredes individuais com vão real na porta | Auditoria |
| 8 | `world/ui/settings_menu.gd` | Erro de sintaxe impedia o jogo de abrir | Ternário sobre `InputEvent` sem tipo inferível | Cast explícito para `InputEventKey` | Execução |
| 9 | `world/player/weapon_data.gd` | `WeaponData` não declarado | Classe criada depois da última varredura do editor | Entrada registrada no cache de classes | Execução |

## Ferramentas de auditoria

- `tools/audit_world.tscn` — força todos os assentamentos a carregar e compara
  cada colisor e NPC com a altura real do terreno; gera `docs/world_audit.json`.
- `tools/check_scripts.tscn` — verifica se todos os scripts do mundo compilam.
- `tools/test_settlements.tscn` — monta os 12 assentamentos das 6 raças.
- `tools/test_swim.tscn`, `tools/test_dash.tscn`, `tools/test_map.tscn` — testes
  de natação, dash e mapa-múndi.

## Situação

- **Corrigido e testado**: itens 1–9 acima.
- **Pendente**: revisão visual detalhada de cada território (a ferramenta não
  permite avaliar imagens renderizadas neste ambiente), densidade de vegetação
  do pântano de Oritio e populações de NPCs por cidade.
