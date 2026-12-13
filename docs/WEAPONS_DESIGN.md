# Aethra — Sistema de Armas (primeiro incremento)

Catálogo das **famílias de armas** e da **afinidade de cada raça**.
Identidade visual: `Aethra_9_Armas_Conceito_Visual.pdf` (concept art; não é
modelo final de produção).

## Regra fundamental

**Todas as seis raças podem utilizar todas as nove famílias.**
A afinidade racial é apenas uma melhoria de eficiência na família
correspondente. Não existem armas bloqueadas por raça.

## As nove famílias

| Família | Afinidade racial | Estilo | Alcance | Velocidade |
|---|---|---|---|---|
| Espadas | Humanos | Combos de corte, estocada e aparo | Curto | Média |
| Arcos | Elfos | Tiro carregado e mobilidade | Longo | Média |
| Manoplas | Dracônicos | Socos, cargas e agarres | Curto | Média |
| Foices | Sombrios | Golpes amplos e dreno de vida | Médio | Lenta |
| Martelos Gigantes | Anões | Impacto pesado e quebra de guarda | Curto | Lenta |
| Clavas | Orcs | Pressão bruta e espinhos | Curto | Média |
| Duas Adagas | Uso geral | Golpes duplos e furtividade | Curto | Rápida |
| Varinha Mágica | Uso geral | Conjuração, buffs e controle | Médio | Média |
| Tridente | Uso geral | Estocadas de alcance e área | Médio | Média |

O **Cajado** não faz parte das nove famílias oficiais: ele existe apenas como
arma legada do sistema de combate (`CombatData.WEAPONS["cajado"]` e seu perfil
de empunhadura), aceito para preservar dados antigos, mas nunca exibido como
família selecionável. Os seletores de UI iteram `WeaponData.ids()`, que devolve
somente as nove oficiais.

Cada família tem a ficha completa (visual, descrição, características,
vantagens, limitações, sinergias sugeridas e progressão) em
`world/player/weapon_data.gd`.

## Afinidade por raça

| Raça | Território | Arma de afinidade |
|---|---|---|
| Humano | Asmeridios | Espada |
| Elfo | Elysiania | Arco |
| Anão | Eldros | Martelo Gigante |
| Orc | Oritio | Clava |
| Dracônico | Ragnar | Manoplas |
| Sombrio | Samodyr | Foice |

A fonte canônica é `ProgressionData.RACES[raça]["arma_afinidade"]`.
`WeaponData.race_affinity()` e `WeaponData.affinity_race()` fazem a consulta.
Duas Adagas, Varinha e Tridente são de uso geral e não têm afinidade racial fixa.

## Eficiência (pendente de aprovação)

`WeaponData.RACIAL_AFFINITY_BONUS` está em **10%** apenas como valor
provisório. Nenhum documento do projeto define o número final. A regra
decidida é: sem penalidade para quem não tem afinidade (todas as raças usam
todas as armas); afinidade soma uma melhoria.

## No código

- `world/player/weapon_data.gd` — catálogo das 9 famílias e regras de afinidade.
- `world/player/progression_data.gd` — cada raça tem `arma_afinidade`.
- `world/player/player_profile.gd` — equipa/valida armas nos slots `arma_1` e
  `arma_2`, inicia com a arma de afinidade da raça e expõe o multiplicador de
  eficiência.
- `world/ui/player_panel.gd` — ao clicar em Arma I/II, abre o seletor com as
  nove famílias; a família de afinidade aparece marcada.

## Pendências de aprovação

1. Valor final do bônus de afinidade racial.
2. Atributos numéricos por família (dano, DPS, alcance em metros, cooldown).
3. Animações e modelos 3D de cada família.
4. Regras de proficiência por classe e subclasse.
5. Se `arma_1`/`arma_2` aceitam a mesma família ou apenas famílias distintas.

> A implementação completa do sistema de itens (armas individuais, 40 livros,
> inventário, drops, combate e persistência) está em
> `docs/ITEMS_DESIGN.md`. Este documento cobre apenas a identidade e a
> afinidade das nove famílias.
