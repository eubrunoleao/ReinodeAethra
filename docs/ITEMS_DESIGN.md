# Aethra — Sistema de Itens

Implementação do sistema de itens do Reino de Aethra (Godot 4.7.2):
armas, Livros de Adição, ícones, modelos 3D, inventário, equipamentos,
drops, combate, PvP e persistência.

Catálogo completo de nomes e bônus: [`CATALOGO_ITENS.md`](CATALOGO_ITENS.md).

## 1. Fontes oficiais

| Documento | Conteúdo |
|---|---|
| `Aethra_9_Armas_Conceito_Visual.pdf` | Prancha das **9 famílias** de armas (arte/identidade). |
| `Aethra_40_Livros_Conceito_Visual.pdf` | Prancha dos **40 Livros**: **20 comuns, 16 épicos, 4 lendários**. |

As pranchas trazem **arte e emblemas**, não nomes, efeitos ou números.
Nomes e descrições dos livros foram derivados do emblema de cada capa, como
solicitado. Os **valores** de bônus são uma proposta de balanceamento e estão
marcados como pendentes de aprovação.

## 2. Ícones individuais (49 arquivos)

Extraídos das pranchas em resolução real (1536×1024), recortados por linha,
com o fundo removido por distância de cor (brilho preservado como
transparência) e exportados em **PNG 1024×1024**:

- `assets/icons/items/livros/livro_<raridade>_<n>.png` — 40 ícones.
- `assets/icons/items/armas/arma_<família>.png` — 9 ícones.

As pranchas são regulares; cada ícone foi recortado da sua célula, com
validação de tamanho consistente dentro de cada linha. O script de extração
fica em `tools/` do fluxo de trabalho (fora do runtime do jogo).

## 3. Arquitetura

```
ItemDef        definição imutável do tipo (ItemCatalog)
ItemData       instância do jogador: uid, quantidade, nível, bônus, ícone
ItemCatalog    fonte central: registra e cria instâncias
Inventory      mochila: pilhas, mover, separar, remover
PlayerProfile  equipamento, livros aplicados, bônus permanentes
PlayerSave     serialização completa (ProfileStore/Account/CloudSave)
DropTable      probabilidades oficiais
RewardService  entrega idempotente de recompensas
WeaponAttachment  modelo 3D preso ao osso da mão
```

- **Definição × instância**: duas armas do mesmo tipo têm `instance_id`,
  nível, bônus e modificadores independentes.
- **Fonte única**: inventário, ficha, drops, interface e salvamento usam
  `ItemCatalog`. Novo item = `ItemCatalog.register(def)`.

## 4. As nove famílias de armas

Todas as seis raças usam todas as nove famílias; a afinidade racial é só
eficiência, nunca bloqueio.

| Família | Afinidade | Modelo 3D |
|---|---|---|
| Espada | Humano | `sword_B` |
| Arco | Elfo | `bow_A_withString` |
| Manoplas | Dracônico | `fistweapon_A_stacked` |
| Foice | Sombrio | alabarde (adaptação documentada) |
| Martelo Gigante | Anão | `hammer_C` |
| Clava | Orc | `hammer_A` (adaptação) |
| Duas Adagas | uso geral | `dagger_A` (uma em cada mão) |
| Varinha Mágica | uso geral | `wand_A` |
| Tridente | uso geral | `spear_A` (haste da lança) |

Cada família tem **três modelos de item** (comum/épica/lendária) = **27 armas**,
com bônus de atributo e modificadores de dano/velocidade/alcance distintos.

### Modelos 3D

- Fonte: **KayKit Fantasy Weapons Bits** (Kay Lousberg, **CC0**), copiado
  para `assets/weapons/kaykit/` em GLTF.
- Fixação: `BoneAttachment3D` nos ossos reais **`hand_r` / `hand_l`** do
  esqueleto (65 ossos), portanto a arma acompanha as animações.
- Duas adagas: uma lâmina em cada mão.
- O modelo acompanha a troca de arma em combate (slots I/II).
- Escala, rotação e posição por família ficam em `WeaponAttachment.MODELS`
  para ajuste fino visual.
- O pack não tem foice/tridente/clava exatos; as adaptações estão anotadas no
  código e devem ser substituídas quando houver modelos oficiais.

## 5. Os 40 Livros de Adição

- 40 registros individuais, com nome, emblema, raridade, descrição e efeito.
- **Consumo permanente**: `PlayerProfile.apply_book()` valida existência,
  duplicidade e presença na mochila; retira o item; grava bônus e registro.
  Um livro nunca é aplicado duas vezes e não pode ser removido depois.
- Livro já aplicado não conta de novo se estiver equipado.
- Interface: Inventário → “Usar permanentemente” com confirmação; aba
  Personagem → slots de livro mostram os aplicados e o total de bônus.

### Balanceamento

Soma dos 40 bônus (proposta): Força 35 · Magia 63 · Mana 600 · Defesa 56 ·
Agilidade 34 · Roubo de Vida 19. Nenhum atributo passa do limite visual de
100 da ficha (exceto mana, que tem escala própria de 1000), e nenhum livro é
obrigatório: cada raridade distribui ganhos entre atributos diferentes.
Valores finais dependem de aprovação.

## 6. Raridade

Hierarquia existente do projeto: Comum → Incomum → Raro → Épico → Lendário
(`ItemData.Rarity`). Os livros usam Comum, Épico e Lendário conforme a
prancha. A raridade define moldura/cor, filtro e tabela de obtenção.

## 7. Drops

| Fonte | Comum | Épico | Lendário |
|---|---|---|---|
| Monstro comum | 30% | 10% | 0,001% |
| PvP | — | — | 0,001% |
| Monstro Antigo | — | — | 60% |

**Premissa pendente**: o documento não define se as rolagens são
independentes ou exclusivas. O padrão é independente; a política é um
parâmetro (`DropTable.Policy.EXCLUSIVA`). `RewardService.grant_once()` impede
recompensa duplicada por evento. Os 4 Monstros Antigos estão preparados com a
tabela lendária de 60%; nomes e associação chefe→item seguem pendentes.

## 8. Combate e PvP

- `CombatController.weapon()` aplica modificadores da instância equipada e o
  multiplicador de afinidade racial.
- `CombatInput` liga teclas, Fighter, alvo, habilidades e troca de arma.
- `EquipmentPower` (PvP) considera raridade, nível, bônus, afinidade e livros
  permanentes.
- `PlayerProfile.stats()` é a única fonte de atributos: base + raça + classe +
  subclasse + nível + equipamentos + livros permanentes.

## 9. Interface

- Aba **Personagem**: atributos, slots de arma, cinco slots de livros
  permanentes, consulta e aplicação de livros com confirmação.
- Aba **Inventário**: grade expansível, filtros, ícones individuais, raridade,
  comparação com o equipado, equipar, usar livro, separar pilha, mover e
  organizar.
- Atalho do inventário: `I` (configurável em Controles).

## 10. Persistência e multiplayer

- Caminho único: `Account` → `CloudSave` → `ProfileStore` → `PlayerSave`.
- Guarda identidade, nível/XP, classe, equipamentos com instâncias, mochila,
  livros aplicados e bônus permanentes, com backup atômico e autosave.
- Não há servidor de jogo neste projeto. `apply_book` e `RewardService` são
  transações únicas destinadas a rodar **somente no servidor** quando houver
  multiplayer; sem backend autenticado, um cliente modificado ainda poderia
  editar o save local.

## 11. Assets externos usados e recomendados

| Asset | Licença | Uso |
|---|---|---|
| KayKit Fantasy Weapons Bits (Kay Lousberg) | **CC0** | modelos 3D das armas (já integrado) |
| Low Poly Weapon Pack (Kickin' It Studios) | uso em jogos, **proibida revenda como modelo 3D** | alternativa; está em FBX, exigiria conversão |

Links: `https://kaylousberg.itch.io/` (KayKit) e a página do pack da Kickin' It
Studios no itch.io. Nenhuma dependência foi baixada: os packs já estavam na
máquina do usuário.

## 12. Testes

`tools/test_items.tscn` verifica catálogo (9 famílias, 27 armas, 40 livros
20/16/4, nomes e ícones únicos), nenhuma exclusividade racial, inventário,
equipamento, fixação 3D nos ossos, livros permanentes, drops oficiais,
idempotência de recompensa e ida-e-volta JSON.

Resultado real em Godot 4.7.2 headless: **345 verificações aprovadas**.
O projeto completo também passou por diagnóstico LSP (**110 arquivos, 0 erros**)
e a cena principal rodou 240 frames headless sem erros.

```sh
godot --headless --path . res://tools/test_items.tscn
```

## 13. Pendências de aprovação

1. Valores finais dos bônus dos livros.
2. Nomes oficiais das armas individuais e quantidade por família.
3. Bônus final de afinidade racial (hoje 10% provisório).
4. Política de rolagem dos drops (independente × exclusiva).
5. Nomes dos 4 Monstros Antigos e suas recompensas.
6. Modelos 3D oficiais das armas (os atuais são adaptações de pack).
7. Ajuste fino visual das transformações de cada arma na mão.
8. Destino do “Cajado” legado (fora das nove famílias oficiais).
9. Regras de proficiência por classe/subclasse.
