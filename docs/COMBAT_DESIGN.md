# Combate de Aethra — Armas, Ataques e Magias

Módulo `world/combat/`. Catálogo de conteúdo + fórmulas + execução em runtime
para as **famílias de arma**: espada, foice, manoplas, arco, cajado, varinha,
tridente, adagas, clava e martelo. Os apelidos `manopla`, `duas_adagas` e
`clavas` são aceitos por `CombatData.resolve_weapon_id()`.

```
world/combat/
  combat_data.gd         Elementos, status, armas, combos e 36 habilidades
  combat_calculator.gd   Poder da arma, crítico, mitigação, cura, recarga
  status_manager.gd      Status em tempo real (DoT, buffs, controle)
  ability_cast.gd        Execução: cone, círculo, projétil, buff, cura, dash
  combat_controller.gd   Mana, recargas, combo, roubo de vida e sinais
```

---

## 1. Atributos e escala

O combate usa os atributos já existentes em `ProgressionData`:

| Atributo | Papel no combate |
|---|---|
| **Força** | Escala principal de espada, foice, manopla, tridente e clavas. |
| **Magia** | Escala principal de cajado e varinha; secundária de foice e tridente. |
| **Mana** | Recurso das habilidades; cresce 10 por nível. |
| **Defesa** | Reduz dano recebido; secundária de espada, manopla e clavas. |
| **Agilidade** | Escala principal de arco e duas adagas; dá crítico. |
| **Roubo de Vida** | Converte parte do dano causado em cura. |

Cada arma tem uma **escala principal** e uma **escala secundária**, então o
mesmo personagem rende diferente conforme a arma.

### Fórmulas

```
poder da arma   = dano_base * (1 + escala * 3%) * (1 + secundária * 1%)
dano bruto      = poder * multiplicador * golpes + bônus de magia
afinidade       = multiplicador elemental contra os status do alvo
crítico         = (chance da arma + bônus da habilidade + agilidade * 0,1%)
dano crítico    = dano bruto * 1,6
mitigação       = 100 / (100 + defesa efetiva * 2)
dano final      = dano bruto mitigado - absorção de escudo
```

`ignora_defesa` (ex.: Perfurar) reduz a defesa efetiva do alvo antes do cálculo.

---

## 2. Elementos

| Elemento | Identidade | Interação |
|---|---|---|
| Físico | Lâminas, impactos e flechas | — |
| Fogo | Queimadura | +35% contra alvo **Congelado** |
| Gelo | Travamento | +20% contra alvo em **Queimadura** |
| Raio | Velocidade e choque | +40% contra alvo **Molhado** |
| Veneno | Dano ao longo do tempo | Envenenado reduz o dano causado |
| Sombra | Drenagem de vida | Foice e adagas |
| Sagrado | Luz e proteção | Espada, varinha e clérigos |
| Arcano | Energia pura | Cajado e varinha |
| Terra | Impacto e atordoamento | +15% contra alvo **Chocado** |
| Vento | Corte rápido | Mobilidade |
| Água | Pressão e condução | Aplica **Molhado** |

As cores de cada elemento alimentam os VFX de `SpellVFX`.

---

## 3. Status

Definidos em `CombatData.STATUS` e controlados por `StatusManager`.

| Status | Tipo | Efeito |
|---|---|---|
| Queimadura | Dano | 10% do dano de origem por segundo, 4 s, até 3 acúmulos. |
| Sangramento | Dano | 7% por segundo, 5 s, até 5 acúmulos. |
| Envenenado | Dano | 8% por segundo, 6 s; dano causado -10%. |
| Congelado | Controle | Velocidade 35%, 2 s. |
| Chocado | Controle | Velocidade 70%, recebe +10% de dano, 2,5 s. |
| Atordoado | Controle | Não age por 1,3 s. |
| Lento | Controle | Velocidade 50%, 3 s. |
| Vulnerável | Debuff | Recebe +20% de dano, 4 s. |
| Molhado | Debuff | +5% de dano recebido; condutor de raio, 5 s. |
| Escudo | Buff | Absorve 25% do dano recebido, 6 s. |
| Regeneração | Buff | Recupera vida por segundo, 5 s. |
| Fúria | Buff | +25% de dano causado, 8 s. |
| Fantasma | Buff | +30% de esquiva, 3 s. |

Um alvo pode ter vários status. O `StatusManager` expõe `speed_multiplier()`,
`damage_taken_multiplier()`, `damage_dealt_multiplier()` e `evasion()` para
movimento, dano e IA.

---

## 4. As famílias de armas

| Arma | Empunhadura | Escalas | Dano base | Vel. | Alcance | Passiva |
|---|---|---|---|---|---|---|
| **Espada** | Uma mão | Força + Defesa | 14 | 1,0 | 3,0 m | Guarda do Cavaleiro: +10% defesa. |
| **Foice** | Duas mãos | Força + Magia | 18 | 0,78 | 3,6 m | Ceifadora: 8% de roubo de vida. |
| **Manoplas** | Uma mão | Força + Defesa | 11 | 1,35 | 2,2 m | Punho de Ferro: 4º golpe atordoa. |
| **Arco** | Duas mãos | Agilidade + Força | 13 | 1,1 | 22 m | Olho de Águia: +15% crítico a 8 m+. |
| **Cajado** | Duas mãos | Magia + Mana | 15 | 0,85 | 18 m | Condutor Arcano: +20% magia. |
| **Varinha** | Uma mão | Magia + Agilidade | 10 | 1,25 | 16 m | Toque Rápido: -20% recarga. |
| **Tridente** | Duas mãos | Força + Magia | 16 | 0,9 | 4,2 m | Maré: acertos aplicam Molhado. |
| **Adagas (Duas Adagas)** | Dupla | Agilidade + Força | 9 | 1,6 | 2,1 m | Dança Dupla: +15% velocidade. |
| **Clava (Clavas)** | Duas mãos | Força + Defesa | 19 | 0,62 | 3,0 m | Impacto Bruto: 30% de splash. |
| **Martelo Gigante** | Duas mãos | Força + Defesa | 21 | 0,55 | 3,2 m | Quebra-Guarda: 20% do dano ignora defesa. |

Cada arma tem um **combo básico** próprio (2 a 4 golpes), com o último golpe
mais forte e às vezes aplicando status. O combo reseta após 1,2 s.

---

## 5. Habilidades (4 por arma)

### Espada
- **Corte Cruzado** — dois cortes em cone, 35% de sangramento.
- **Investida do Cavaleiro** — avança 4 m e atordoa.
- **Lâmina Solar** — arco sagrado amplo com queimadura.
- **Guarda do Cavaleiro** — escudo + regeneração.

### Foice
- **Ceifa das Almas** — arco sombrio largo, vulnerável e roubo de vida extra.
- **Vórtice Sombrio** — redemoinho em área que aplica lentidão.
- **Colheita Sangrenta** — três ceifadas com sangramento e drenagem.
- **Véu da Ceifadora** — fantasma (esquiva) + fúria.

### Manopla
- **Combo Meteoro** — três socos com chance de atordoar.
- **Soco Sísmico** — cratera em área, atordoa 50%.
- **Guarda de Ferro** — escudo por 6 s.
- **Contra-Golpe** — acerta com crítico alto e ganha fúria.

### Arco
- **Tiro Certeiro** — projétil com +25% de crítico.
- **Chuva de Flechas** — quatro quedas em área no alvo, sangramento.
- **Flecha Venenosa** — projétil que envenena.
- **Tiro Duplo** — duas flechas rápidas.

### Cajado
- **Bola de Fogo** — projétil incandescente com queimadura.
- **Tempestade Arcana** — explosão em área com vulnerabilidade.
- **Raio em Cadeia** — relâmpago com choque.
- **Escudo Arcano** — escudo + regeneração.

### Varinha
- **Dardo Mágico** — projétil rápido e barato.
- **Prisão de Gelo** — projétil que congela.
- **Cura Menor** — cura escalando com magia + regeneração.
- **Teleporte Arcano** — avanço de 4,5 m instantâneo.

### Tridente
- **Perfurar** — duas estocadas que ignoram 25% da defesa.
- **Maré Violenta** — giro amplo que molha e retarda.
- **Chamado do Trovão** — raio em área no alvo, choque.
- **Guarda da Maré** — escudo aquoso.

### Duas Adagas
- **Dança das Lâminas** — quatro cortes rápidos com crítico extra.
- **Golpe nas Sombras** — avanço curto e backstab crítico com vulnerável.
- **Toxina Letal** — corte leve que garante envenenamento.
- **Passo Fantasma** — dash curto com esquiva.

### Clavas
- **Golpe Demolidor** — pancada pesada com atordoamento.
- **Terremoto** — golpe no chão em área circular.
- **Fúria Selvagem** — +25% de dano por 8 s.
- **Esmagar** — golpe brutal com alto crítico e vulnerável.

### Martelo Gigante
- **Onda de Choque** — impacto no chão que atordoa em área.
- **Pilar de Terra** — coluna de pedra sob o alvo marcado.
- **Quebra-Guarda** — ignora 40% da defesa e aplica vulnerável.
- **Forja de Guerra** — escudo + fúria ao mesmo tempo.

---

## 6. Usando no jogo

### Jogador

```gdscript
# Um CombatController como filho do PlayerController.
var combat := CombatController.new()
combat.profile = profile
combat.weapon_id = "espada"
player.add_child(combat)

# Ao clicar com o botão esquerdo (ataque básico):
combat.use_basic_attack(facing_dir)

# Ao apertar uma tecla de habilidade:
combat.use_ability("espada_corte_cruzado", facing_dir)
```

Sinais úteis para HUD e IA: `ability_used`, `ability_failed`, `mana_changed`,
`damage_dealt`, `healed`, `combo_advanced`.

### Alvo (NPC/monstro/jogador)

O alvo entra no grupo `combat_target` e implementa:

```gdscript
func take_damage(payload: Dictionary) -> void:
    vida -= payload["dano"]
    # payload: {dano, elemento, critico, absorvido, origem}

func apply_status(id: String, duration: float, power: float) -> void:
    status_manager.apply(id, duration, power)

func defense_value() -> float:
    return profile.stat("defesa")

func heal(amount: float) -> void:
    vida = min(vida + amount, vida_max)
```

Um filho `StatusManager` chamado exatamente `StatusManager` é detectado
automaticamente por habilidades e pelo controlador.

### Árvore de status nos alvos

```
NPC (CharacterBody3D, grupo "combat_target")
├── StatusManager
├── Hitbox (Area3D)      # opcional: o AbilityCast sobe a hierarquia
└── CombatController     # opcional, para NPCs que atacam
```

### Controles sugeridos

- **Clique esquerdo / RB**: ataque básico (combo).
- **1–4 / X, Y, B, A**: habilidades da arma.
- **Q**: trocar arma.
- **Shift**: esquiva (já existe como rolamento no controlador do jogador).

---

## 7. Balanceamento e expansão

- Os multiplicadores são pontos de partida; ajuste em `CombatData.ABILITIES`.
- Adicionar uma arma: crie a entrada em `WEAPONS` e as habilidades em
  `ABILITIES`; `CombatData.validate()` acusa ids faltando.
- Adicionar um status: registre em `STATUS` com `modificadores` e, se for
  dano ao longo do tempo, `dano_fracao` e `tick`.
- Adicionar um elemento: registre em `ELEMENTS` e, se houver afinidade, em
  `CombatCalculator.element_interaction()`.
- O teste `tools/test_combat.tscn` valida o catálogo e imprime um cálculo de
  dano de exemplo.
