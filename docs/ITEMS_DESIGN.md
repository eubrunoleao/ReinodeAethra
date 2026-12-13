# Aethra — Sistema de Itens

Implementação do sistema de itens do Reino de Aethra (Godot 4.7.2):
armas, Livros de Adição, inventário, equipamentos, drops, combate e
persistência.

## 1. Fontes oficiais e o que elas realmente contêm

| Documento | Conteúdo extraído |
|---|---|
| `Aethra_9_Armas_Conceito_Visual.pdf` | Prancha conceitual das **9 famílias** de armas. Só arte e identidade visual: **não traz nomes individuais, atributos, dano nem animações**. |
| `Aethra_40_Livros_Conceito_Visual.pdf` | Prancha dos **40 Livros de Adição**: **20 comuns, 16 épicos, 4 lendários**. Só arte de capa: **não traz nomes, efeitos nem atributos**. |

Consequência obrigatória: a quantidade oficial (40 livros, 9 famílias) foi
preservada, mas todo dado individual que não existe no documento está marcado
`pendente_aprovacao = true` e nenhum nome foi inventado como se fosse
canônico.

## 2. Arquitetura

```
ItemDef        definição imutável do tipo (ItemCatalog)
ItemData       instância de um jogador: uid, quantidade, nível, bônus
ItemCatalog    fonte central: registra e cria instâncias
Inventory      mochila (espaços, pilhas, mover, separar, remover)
PlayerProfile  ficha: equipamento, livros aplicados, bônus permanentes
PlayerSave     serialização completa (usada por ProfileStore/Account/CloudSave)
DropTable      probabilidades oficiais
RewardService  entrega itens e impede recompensa duplicada
```

- **Definição × instância**: dois jogadores podem ter a mesma arma com
  `instance_id`, nível, bônus e modificadores diferentes.
- **Fonte única**: inventário, equipamento, drops, interface e salvamento
  consultam `ItemCatalog`. Nada de listas duplicadas.
- **Expansão**: novo item = `ItemCatalog.register(def)`; nenhuma reconstrução.

### Armadilha evitada

`CombatData.WEAPONS` cuida de parâmetros de combate (dano, alcance, combo) e
`WeaponData.WEAPONS` cuida de identidade, visual e afinidade. Não são duas
fontes do mesmo dado: um é balanceamento, o outro é identidade. `ItemCatalog`
liga os dois ao criar as armas.

## 3. As nove famílias de armas

Todas as seis raças podem usar todas as nove famílias. A afinidade é apenas
eficiência (`WeaponData.efficiency_multiplier`), nunca bloqueio.

| Família | Afinidade | Estilo |
|---|---|---|
| Espadas | Humano | combos de corte, estocada e aparo |
| Arcos | Elfo | tiro carregado e mobilidade |
| Manoplas | Dracônico | socos, cargas e agarres |
| Foices | Sombrio | golpes amplos e dreno |
| Martelos Gigantes | Anão | impacto pesado e quebra de guarda |
| Clavas | Orc | pressão bruta e espinhos |
| Duas Adagas | uso geral | golpes duplos e furtividade |
| Varinha Mágica | uso geral | conjuração, buffs e controle |
| Tridente | uso geral | estocadas de alcance e área |

**Armas individuais**: cada família tem 3 modelos cadastrados
(comum/épica/lendária): **27 armas**. Nomes individuais são provisórios
(“Espada Épica”), porque a prancha oficial define a família, não a arma.
Modificadores por raridade: dano, velocidade e alcance.

> `CombatData.WEAPONS` também mantém um “Cajado”, que **não** é uma das nove
> famílias oficiais. Foi preservado por já ter habilidades próprias.
> PENDENTE DE APROVAÇÃO: manter como arma extra, fundir com a Varinha ou remover.

## 4. Os 40 Livros de Adição

- 40 registros individuais: `livro_comum_01..20`, `livro_epica_01..16`,
  `livro_lendaria_01..04`.
- Cada um tem id, número, raridade, nome provisório, descrição, visual da
  prancha e efeito.
- **Efeito provisório**: como a prancha não define efeitos, cada livro recebe
  um bônus provisório em um atributo (ciclo Força → Magia → Mana → Defesa →
  Agilidade → Roubo de Vida), com magnitude por raridade. Está marcado
  `efeito_provisorio = true` e deve ser substituído pela especificação oficial.
- **Consumo permanente**: `PlayerProfile.apply_book()` valida existência,
  duplicidade e presença na mochila, retira o item e só então grava o bônus e
  o registro em `applied_books`. Um livro nunca é aplicado duas vezes.
- Um livro já aplicado não conta de novo se estiver equipado em slot.
- Interface: aba Inventário → “Usar permanentemente” com confirmação;
  aba Personagem → slots de livro mostram os aplicados e a consulta dos bônus.

## 5. Raridade

Hierarquia existente do projeto (não foi criada outra):
Comum → Incomum → Raro → Épico → Lendário (`ItemData.Rarity`).

Os livros usam apenas Comum, Épico e Lendário, conforme a prancha. A
raridade define moldura/cor, filtro e critério de obtenção.

## 6. Drops e obtenção

Probabilidades oficiais preservadas (`DropTable.CHANCE`):

| Fonte | Comum | Épico | Lendário |
|---|---|---|---|
| Monstro comum | 30% | 10% | 0,001% |
| PvP | — | — | 0,001% |
| Monstro Antigo | — | — | 60% |

**PREMISSA PENDENTE DE APROVAÇÃO**: o documento não diz se as rolagens são
independentes, exclusivas ou condicionadas a uma tabela. A implementação
padrão usa **rolagens independentes** (cada raridade tem a própria chance).
A política é um parâmetro (`DropTable.Policy.EXCLUSIVA`), então mudar a
decisão não exige reescrever o código.

- `RewardService.grant_once(event_id, ...)` impede a mesma recompensa duas
  vezes; o servidor deve persistir os ids de evento.
- Os **4 Monstros Antigos** estão preparados (`ANCIENT_MONSTERS`) com a tabela
  lendária de 60%. Nomes e associação chefe→item continuam pendentes.
- O gancho de morte de monstro ainda não existe no mundo: `RewardService` é a
  API pronta para ser chamada quando o sistema de monstros chegar.

## 7. Combate e PvP

- `CombatController.weapon()` aplica os modificadores da instância equipada
  (dano, velocidade e alcance) e o multiplicador de afinidade racial.
- `CombatInput` já liga teclas, Fighter, alvo e troca de arma; a arma trocada
  é lida do `PlayerProfile` (aceita `ItemData` ou id de família).
- `EquipmentPower` (PvP) considera raridade, nível, bônus, afinidade e agora
  também os **livros permanentes**.
- Nenhum atributo paralelo: armas e livros entram em `PlayerProfile.stats()`,
  que alimenta a ficha, o combate e o PvP.

## 8. Interface

- **Aba Personagem** (`character_tab.gd`): atributos, slots de arma, cinco
  slots de livros (mostram os permanentes aplicados), consulta de bônus e
  aplicação com confirmação.
- **Aba Inventário** (`inventory_tab.gd`): grade expansível, filtros por
  categoria, detalhes, raridade, comparação com o item equipado, equipar,
  usar livro permanente, separar pilha, mover entre espaços e organizar.
- Tecla de atalho do inventário: `I` (configurável em Controles).

## 9. Persistência e multiplayer

- O progresso é gravado por `Account` → `CloudSave` → `ProfileStore` →
  `PlayerSave`. Um único caminho, local versionado e sincronização opcional.
- O snapshot guarda: identidade, nível/XP, classe, equipamentos (com
  instâncias), mochila com quantidades, livros aplicados e bônus permanentes.
- Salvamento automático a cada 30 s, ao fechar a ficha e ao sair do mundo.
- **Autoridade do servidor**: não há servidor de jogo neste projeto. As APIs
  (`apply_book`, `RewardService`) foram escritas como transações únicas que
  devem rodar apenas no servidor quando houver multiplayer. O cliente nunca
  deve ser a autoridade sobre itens ou recompensas.
- Riscos assumidos: sem validação server-side real, um cliente modificado
  ainda poderia editar o save local. Isso exige backend autenticado, fora do
  escopo deste repositório.

## 10. Testes

`tools/test_items.gd` / `tools/test_items.tscn` cobrem:

- 9 famílias, 27 armas, 40 livros (20/16/4), ids únicos;
- nenhuma exclusividade racial em nenhuma combinação raça × família;
- empilhamento, separação, movimentação e remoção transacional;
- equipar arma com instância própria e mods de combate;
- aplicação de livro, bônus único, recusa de duplicata/ausente/desconhecido;
- probabilidades oficiais e 60% lendário medido em 10 mil rolagens;
- recompensa idempotente por evento;
- ida e volta completa por JSON preservando instâncias, livros e bônus.

Execução real (Godot 4.7.2, headless): **283 verificações, todas aprovadas**.

```sh
godot --headless --path . res://tools/test_items.tscn
```

## 11. Pendências de aprovação

1. Nomes e efeitos oficiais dos 40 livros.
2. Nomes oficiais das armas individuais e quantidade por família.
3. Valor final do bônus de afinidade racial (hoje 10% provisório).
4. Política de rolagem dos drops (independente × exclusiva).
5. Nomes dos 4 Monstros Antigos e associação com recompensas.
6. Destino do “Cajado” legado.
7. Modelos 3D e animações de cada família (a prancha é arte conceitual).
8. Regras de proficiência por classe/subclasse.
9. Se `arma_1` e `arma_2` podem repetir a mesma família.
10. Balanceamento numérico das armas e dos livros provisórios.
