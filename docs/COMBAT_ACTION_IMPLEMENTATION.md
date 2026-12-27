# Combate de Ação, Troca de Armas e Quatro Habilidades

Implementação sobre o projeto existente de Aethra (Godot 4.7.2), aproveitando
o sistema PvP já criado (`Fighter`, `Hitbox`, `Hurtbox`, `DamageSystem`,
`PvpSession`) e o catálogo de armas/habilidades de `CombatData`.

---

## 1. Inventário de recursos examinados

### Já existentes no projeto

- **Armas 3D**: `assets/weapons/kaykit/` com glTF de espada, arco, manoplas,
  foice (adaptada), martelo, clava, adagas, varinha e tridente.
- **Afixação de armas**: `world/player/weapon_attachment.gd` usa
  `BoneAttachment3D` nos ossos `hand_r`/`hand_l`.
- **Animações**: UAL1/UAL2 com 43 animações cada. Usadas:
  `Sword_Regular_A/B/C`, `Sword_Regular_A_Rec`, `Sword_Heavy_Combo`,
  `Sword_Dash`, `Sword_Block`, `Punch_Jab`, `Punch_Cross`, `OverhandThrow`,
  `Spell_Simple_Enter/Exit/Shoot`, `Roll`, `Hit_Chest`, `Hit_Knockback`.
- **VFX 3D**: `tidebone/effects/` (HealPulse_Holy, ShieldBubble_Azure,
  AttackUp_Ember, LevelUp_Gold, HandCircle_Rose, Shield_Verdant) e
  `addons/pd_arcane_vfx/effects/` (Magic_Circle, Energy_Orb, Arcane_Sparkles).
- **Ícones**: `assets/packs/armas_kaykit/icons/` (8 ícones de armas),
  `assets/packs/efeitos/ability_icons/` (6 ícones de habilidade).
- **Texturas e shaders**: `assets/packs/efeitos/stylized/`,
  `world/vfx/spell_vfx.gd` e a biblioteca `addons/vfx_library/`.
- **UI**: `world/ui/player_panel.gd`, `settings_menu.gd` e o tema escuro
  medieval já usado pelo projeto.

### Origem externa lida em `C:\IA Local\Efeitos`

- `Armas/` (KayKit glTF + ícones, Low Poly Weapon Pack).
- `ability_icon_set_free/`.
- `Classic Dark Fantasy RPG UI Kit/`.
- `ElementalMagicFXFree/`.
- `PixelDreamer_Arcane_VFX_Free_Godot4/`.
- `Tidebone_HealingMagicFX/`, `Tidebone_BuffShieldFX/`, `TinyLanternGlowVFX/`.

Os pacotes `stylized` do projeto dependem de um addon `stylized_vfx` que não
existe no repositório; por isso os efeitos 3D usados vêm de `tidebone` e
`pd_arcane_vfx`, que foram trazidos com suas dependências completas.

---

## 2. Arquitetura

```
world/combat/
  weapon_manager.gd      Dois slots, troca com estados, RPC, animações
  skill_manager.gd       Quatro slots por arma, recarga, custo, RPC
  combat_input.gd        Entrada e resolução de conflito 1/2 × Alt+1..4
  vfx_manager.gd         Biblioteca 3D, qualidade, cache e pool de instâncias
  combat_controller.gd   Execução de combo/habilidades e hitboxes
  hitbox.gd / hurtbox.gd Detecção contínua e partes do corpo
  fighter.gd             Vida, mana, postura, bloqueio e esquiva
  damage_system.gd       Dano centralizado
  level_scaling.gd       Curva de níveis
  equipment_power.gd     Compensação por equipamentos
  pvp_rules.gd           Regras por modo
  pvp_session.gd         Autoridade do servidor e RPCs
world/ui/
  combat_hud.gd          Retrato, arcos, slots de arma e habilidades
  combat_arc_gauge.gd    Arcos semicirculares desenhados
world/shaders/
  portrait_circle.gdshader  Recorte circular do retrato
```

Integração: `WorldRoot._build_player_combat()` instancia todos os módulos no
jogador real (`/root/Mundo/Humano_Masculino`) e o HUD na cena.

---

## 3. Troca de armas

- Slots lidos de `PlayerProfile.equipped_weapon_id("arma_1"/"arma_2")`.
- **Scroll cima** seleciona o slot 1; **scroll baixo**, o slot 2.
- **1** e **2** selecionam diretamente quando o modificador de habilidade não
  está pressionado.
- **R** alterna entre os dois slots.

Máquina de estados:

1. valida slot, arma e estado (`Fighter.can_act()`, ataque/conjuração em andamento);
2. toca a animação de guardar;
3. na metade (45%), troca `CombatController`, `WeaponAttachment` e skills;
4. toca a animação de sacar;
5. finaliza e libera.

Trocas simultâneas são recusadas. O slot ativo é destacado em dourado na HUD.
No multiplayer, `request_switch` → `apply_switch` são RPCs; o servidor valida.

---

## 4. Conflito de teclas

- `ability_1..4` usam `KeyModifierMask` no InputMap (padrão **Alt+1..4**).
- `weapon_slot_1`/`weapon_slot_2` usam as mesmas teclas **sem** modificador.
- `CombatInput.should_switch_weapon(mask, alt, ctrl, shift)` decide a
  prioridade: se o modificador configurado está pressionado, a tecla pertence
  à habilidade; caso contrário, à troca de arma.
- O modificador pode ser trocado na aba Controles (botão ao lado da tecla):
  nenhum, Alt, Ctrl ou Shift.
- `Settings.resolve_action()` é puro e testável: resolve tecla + modificador.

---

## 5. Quatro habilidades ativas

`SkillManager` mantém exatamente quatro slots:

- `slots[i] = CombatData.abilities_of(arma)[i]`;
- ao trocar de arma, `weapon_equipped` dispara `refresh()`;
- `use_slot()` valida arma, troca em andamento, ação em andamento, recarga e mana;
- `cooldown_remaining()` e `cooldown_total()` alimentam a HUD;
- a HUD também pode ativar o slot por clique (a direção de mira vem do jogador).

O catálogo oficial tem **36 habilidades** nas nove famílias do design e mais
4 do cajado (extensão), totalizando 40 entradas em `CombatData.ABILITIES`.
Cada família tem: habilidade rápida, ofensiva de impacto, mobilidade/controle
ou defesa e uma especial.

---

## 6. VFX

`VFXManager`:

- mapeia `kind` + elemento oficial para cenas 3D reais;
- usa cache de `PackedScene`;
- limita efeitos simultâneos por preset (`mínimo` 4, `baixo` 8, `médio` 14,
  `alto` 22, `ultra` 32);
- escala partículas pelo `Settings.particles` e pela qualidade;
- reduz luzes dinâmicas nos presets baixos;
- recicla instâncias em pool por caminho, reiniciando emissores ao reutilizar;
- libera a instância mais antiga quando o teto estoura.

Integração: `AbilityCast._play_rich_vfx()` chama o `VFXManager` encontrado no
grupo `vfx_manager`; o `SpellVFX` continua como camada de fallback e para
texturas procedurais.

---

## 7. HUD

Layout pedido e implementado:

- retrato 3D circular à esquerda (shader de recorte);
- dois arcos semicirculares: vida à esquerda, mana à direita, **sem números**;
- nome e nível abaixo;
- status ativos;
- barra central inferior com **2 slots de arma + 4 slots de habilidade**;
- slot ativo em dourado;
- cobertura escura progressiva sobre o ícone durante a recarga;
- moldura do alvo travado, vida e nível;
- números de dano flutuantes e feed de eventos.

Os slots são clicáveis: arma troca, habilidade executa.

---

## 8. Multiplayer

RPCs implementados:

- `WeaponManager.request_switch` / `apply_switch` / `switch_rejected`.
- `SkillManager.request_skill` / `apply_skill` / `skill_rejected`.
- `PvpSession.request_attack` / `confirm_attack` (já existente), além dos
  validadores de alcance, linha de visão, cadência, recarga e latência.

O projeto continua sem transporte multiplayer (`MultiplayerPeer`). Os RPCs e a
autoridade do servidor estão prontos, mas a sincronização real entre clientes
depende de adicionar o transporte.

---

## 9. Testes executados

`tools/test_combat.tscn`:

```
COMBATE OK
```

Cobre: catálogo (10 armas, 40 habilidades, 36 oficiais), nove famílias,
carregamento de duas armas, quatro slots, troca com bloqueio de simultâneas,
aplicação no meio da troca, atualização de skills, bloqueio por atordoado,
conflito de teclas Alt+1 × 1, modificador configurável, biblioteca de VFX,
instanciação real de efeito, expiração e reutilização do pool.

`tools/test_pvp.tscn`:

```
PVP OK (0 falha(s))
```

Cena principal executada no Godot pelo MCP com os módulos
`/root/Mundo/Humano_Masculino/{Fighter,Combat,WeaponManager,SkillManager,CombatInput,WeaponAttachment}`
e `CombatVFX`/`CombatHUD` ativos, sem erros de runtime.

---

## 10. Limitações e pendências

1. **Transporte multiplayer** e sincronização de animações/VFX entre clientes.
2. **Ícones definitivos por habilidade**: hoje há 6 ícones-base + tint
   elemental + ícones de arma; arte única por habilidade ainda falta.
3. **Ajuste fino dos encaixes das armas nas mãos**: offsets do
   `WeaponAttachment` são estimativas e precisam de inspeção visual em cada raça.
4. **Janelas de animação**: as hitboxes usam janelas de tempo; alinhar cada
   frame de impacto das animações UAL é refinamento pendente.
5. **Fighter em NPCs/monstros** do bestiário.
6. **Efeitos `stylized` do projeto**: inutilizáveis enquanto o addon
   `stylized_vfx` não for adicionado.
7. **Testes com múltiplos clientes e latência real**.
8. **Balanceamento fino** dos 40 conjuntos de habilidades em PvP e PvE.
