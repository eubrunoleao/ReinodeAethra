# PvP de Aethra — Arquitetura Implementada

Combate de ação em terceira pessoa, sobre a base existente do projeto, sem
substituir personagens, armas, atributos ou interfaces válidas.

---

## 1. Auditoria inicial

O que já existia:

- `PlayerController` (movimento, câmera em terceira pessoa, salto, blink).
- `PlayerProfile` (raça, classe, subclasse, nível, XP, equipamentos e itens).
- `ProgressionData` (seis atributos e catálogo de raças/classes).
- `WeaponData` (famílias de armas e afinidade racial).
- `ItemData`/`Inventory` (raridade, bônus e slots).
- Personagens com `CharacterBody3D` e uma cápsula de colisão por raça.
- `Settings` (InputMap persistido).

O que **não existia**:

- Vida, dano, hitbox, hurtbox, esquiva com i-frames, bloqueio ou postura.
- Sistema de combate ligado ao jogador.
- Transporte ou sincronização multiplayer (`@rpc`, ENet, MultiplayerSynchronizer).

As dimensões raciais foram lidas das cápsulas reais das cenas importadas, não
de uma escala genérica.

---

## 2. Módulos

```
world/combat/
  combat_data.gd          Armas, 40 habilidades, 11 escolas e 13 status
  combat_calculator.gd    Poder da arma, crítico, mitigação, cura
  combat_controller.gd    Mana, recargas, combo, roubo de vida, cast
  ability_cast.gd        Execução: cone, área, projétil, buff, cura, dash
  hitbox.gd               Varredura contínua, janela ativa, hit único
  hurtbox.gd              Cabeça/tronco/pernas por raça
  race_body_data.gd       Dimensões raciais de colisão e hurtbox
  combat_layers.gd        Camadas de colisão do combate
  fighter.gd              Vida, mana, postura, bloqueio, esquiva, status
  damage_system.gd        Fórmula central de dano
  level_scaling.gd        Curva de nível com retornos decrescentes
  equipment_power.gd      Nota real de equipamentos e compensação
  pvp_rules.gd            Regras por modo e normalização temporária
  pvp_session.gd          Autoridade do servidor, RPCs, latência, validação
  target_lock.gd          Travamento de alvo opcional
  combat_input.gd         Teclas de combate do jogador
world/ui/combat_hud.gd     Vida/mana/postura, status, recargas, alvo, dano
```

Integração: `WorldRoot._build_player_combat()` adiciona `Fighter`,
`CombatController`, `TargetLock`, `CombatInput` e `CombatHUD` ao jogador já
existente.

---

## 3. Hitbox, hurtbox e colisão

São três coisas separadas:

| Componente | Função | Implementação |
|---|---|---|
| Colisão | Impedir atravessar o mundo | Cápsula do `CharacterBody3D` |
| Hurtbox | Área que pode receber dano | `Hurtbox` (Area3D, camada própria) |
| Hitbox | Volume ativo do golpe | `Hitbox` (varredura física contínua) |

### Dimensões por raça

| Raça | Altura (m) | Raio (m) | Coleção de hurtbox |
|---|---|---|---|
| Humano | 1,800 | 0,350 | cabeça, tronco, pernas |
| Elfo | 1,836 | 0,350 | cabeça, tronco, pernas |
| Anão | 1,296 | 0,301 | cabeça, tronco, pernas (compactas) |
| Orc | 1,890 | 0,378 | cabeça, tronco, pernas (tronco largo) |
| Draconiano | 1,944 | 0,371 | cabeça, tronco, pernas |
| Sombrio | 1,872 | 0,350 | cabeça, tronco, pernas |

As hurtboxes são calculadas a partir da altura, raio, ombros e massa de cada
raça. Chifres, caudas e efeitos visuais não entram na hurtbox.

Multiplicadores: cabeça 1,5 · tronco 1,0 · pernas 0,8.

### Volume de golpe por família

| Família | Largura × altura | Alcance |
|---|---|---|
| Espada | 1,10 × 1,20 | 3,0 m |
| Foice | 2,00 × 1,10 | 3,6 m |
| Manoplas | 0,80 × 0,80 | 2,2 m |
| Tridente | 0,60 × 1,00 | 4,2 m |
| Adagas | 0,90 × 0,90 | 2,1 m |
| Clava | 1,40 × 1,30 | 3,0 m |
| Martelo | 1,60 × 1,40 | 3,2 m |
| Arco/Cajado/Varinha | projétil esférico | alcance da arma |

A `Hitbox` interpola até 12 posições entre o quadro anterior e o atual. Cada
`attack_id` atinge cada hurtbox uma única vez; multi-hit exige intervalo
explícito.

---

## 4. Fórmula de dano

```
poder da arma  = dano_base · (1 + escala·3%) · (1 + secundária·1%)
dano bruto     = poder · multiplicador · golpes + bônus de magia
curva de nível = 1 + 0,06·d + 0,0025·d²        (d ≥ 0)
                 1 / (mesma curva com |d|)      (d < 0)
compensação    = clamp((nota_atacante - nota_alvo) / nota_alvo · 0,5, ±teto)
mitigação      = 100 / (100 + defesa_efetiva · 2)
resistência    = 1 - resistência_elemento
dano PvP       = bruto · nível · equipamento · mitigação · resistência · 0,85
limite         = vida_máxima_alvo · fração_do_modo
```

- O crítico (×1,6) já entra no dano bruto.
- O dano mínimo é 1 e o máximo é 100 000.
- Roubo de vida é multiplicado pelo coeficiente do modo (25–35%).
- Os seis elementos oficiais são Luz, Fogo, Vento, Terra, Sombrio e Água;
  as escolas menores (gelo, raio, veneno, arcano, físico) são agrupadas
  neles para resistência.

---

## 5. Curva de níveis

Retornos decrescentes: a diferença pesa, mas não explode.

| Diferença | Multiplicador | Leitura |
|---|---|---|
| 0 | 1,00 | equilibrado |
| 1 | 1,06 | quase neutro |
| 3 | 1,20 | relevante |
| 5 | 1,36 | considerável |
| 10 | 1,85 | clara |
| 15 | 2,46 | expressiva |
| 20+ | 3,00 (limite) | máxima |

Os atributos do `PlayerProfile` continuam contando por cima dessa curva; ela
existe para moldar o confronto PvP, não para apagar a progressão.

---

## 6. Compensação por equipamentos

A nota de equipamento considera:

- poder da arma para os atributos atuais;
- bônus permanentes dos itens;
- raridade;
- nível do item;
- afinidade racial;
- livros de adição.

Ela não soma o nível do item ao nível do jogador. A diferença relativa é
convertida em vantagem de dano parcial (50% da diferença, limitada pelo modo).

---

## 7. Modos

| Modo | Curva de nível | Teto de equipamento | Normalização | Roubo de vida | Limite por golpe |
|---|---|---|---|---|---|
| Duelo | 0,75 | 30% | 0% | 35% | 45% da vida |
| PvP Livre | 1,00 | 35% | 0% | 30% | 60% |
| Arena | 0,55 | 25% | 35% | 25% | 35% |
| Grupo | 0,85 | 30% | 0% | 30% | 50% |
| Evento | 0,65 | 30% | 15% | 30% | 45% |

A normalização da arena é temporária: comprime parte do bônus de equipamento,
mas preserva raça, classe, nível e build. Nada é gravado no perfil.

---

## 8. Combos, esquiva, bloqueio e postura

- **Combo**: 2 a 4 golpes por arma, com janela de 1,2 s e trava de execução.
- **Esquiva**: 0,22 s de i-frames em 0,42 s de animação, recarga de 0,8 s.
- **Bloqueio**: frontal de 140°, reduz 60% do dano e gasta postura;
  postura zerada quebra a guarda (1,2 s atordoado).
- **Postura**: regenera fora do bloqueio; ataques pesados empurram mais.
- **Atordoamento**: impede agir; `Fighter.can_act()` consulta o status.

---

## 9. Autoridade do servidor e antiabuso

`PvpSession` valida antes de qualquer dano:

- participante existe, está vivo e não é o próprio atacante;
- carimbo de tempo dentro da janela (±0,25 s para trás, +0,20 s para frente);
- cadência máxima de 6 ataques/s;
- recarga da habilidade;
- arma e habilidade válidas e pertencentes à arma;
- alcance da arma com folga por tipo;
- linha de visão por raycast contra o mundo;
- posição do alvo compensada por histórico de até 250 ms.

O dano é calculado **no servidor** com os dados reais dos `Fighter`; o cliente
nunca envia números de dano. Os RPCs `request_attack`, `confirm_attack`,
`request_duel`, `respond_duel` e `duels_changed` já estão definidos para quando
houver um `MultiplayerPeer`.

---

## 10. Interface

`CombatHUD` mostra:

- vida, mana e postura do jogador;
- nível e raça;
- status ativos com tempo;
- quatro habilidades, tecla, custo e recarga;
- moldura do alvo travado com vida e nível;
- indicador de combate livre × alvo fixado;
- números de dano flutuantes e um feed curto de eventos (bloqueio, esquiva,
  crítico, cura, guarda quebrada).

---

## 11. Teclas padrão

| Ação | Tecla |
|---|---|
| Ataque | F |
| Bloquear | V |
| Esquivar | C |
| Habilidades | 1, 2, 3, 4 |
| Travar alvo | T |
| Trocar arma | R |

Todas entram no `Settings` e podem ser remapeadas na aba de controles.

---

## 12. Testes executados

`tools/test_pvp.tscn` (headless pela MCP):

```
PVP OK (0 falha(s))
```

Cobre: catálogo, curva de níveis (1v1, 1v2, 1v3, 5v7, 7v10, 10v15), equipamento
superior × raridade, teto de compensação, dimensões raciais, dano positivo,
limite por golpe, bloqueio frontal, esquiva, status ao longo do tempo,
varredura de hitbox com acerto único, alcance, ataque através de parede,
resolução autoritativa, cadência e agrupamento elemental.

`tools/test_combat.tscn`:

```
COMBATE OK
```

---

## 13. Pendências honestas

1. **Transporte multiplayer real**: o projeto não tem `MultiplayerPeer`,
   `MultiplayerSynchronizer` ou servidor dedicado. Os RPCs e validadores estão
   prontos, mas o transporte/sincronização de clientes ainda precisa ser criado.
2. **Janelas de animação reais**: as hitboxes usam janelas de tempo da
   habilidade; ligá-las aos clipes UAL de ataque exige mapear os nomes das 43
   animações e ajustar os eventos de golpe.
3. **NPCs e monstros**: o bestiário existe como asset, mas ainda não há
   `Fighter`/`CombatController` neles; o PvP jogador × jogador já está pronto.
4. **Modelos 3D das dez armas**: o catálogo e as hitboxes existem; as armas
   visuais ainda precisam ser anexadas aos ossos da mão.
5. **Testes com múltiplos clientes e latência real**: depende do item 1.
6. **Animação de dano/reação, knockdown e parry** podem ser adicionados sobre
   o `Fighter` sem mudar a arquitetura.
