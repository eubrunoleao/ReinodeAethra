# Menu inicial

Tela de entrada do Aethra, aberta antes do mundo. Substitui `world/world.tscn`
como cena principal do projeto.

## Fluxo

```
MainMenu
├── Início ......... ServerBrowser → mundo local ou servidor online
├── Configurações .. reaproveita world/ui/settings_menu.gd
├── Créditos ....... Bruno L · Italo C
└── Sair ........... encerra o jogo
```

O chip no canto superior direito mostra o perfil e conecta a conta Google.

## Arquivos

| Arquivo | Função |
|---|---|
| `scenes/menu/main_menu.tscn` | Cena principal |
| `scenes/menu/server_browser.tscn` | Lista e entrada em servidores |
| `scenes/menu/settings_screen.tscn` | Configurações no menu |
| `scenes/menu/credits_screen.tscn` | Créditos |
| `scripts/menu/main_menu.gd` | Navegação e layout da tela inicial |
| `scripts/menu/server_browser.gd` | Lista, filtros, conexão direta e entrada no mundo |
| `scripts/menu/profile_chip.gd` | Avatar/nome e ações da conta Google |
| `scripts/menu/menu_background.gd` | Fundo animado leve |
| `scripts/menu/logo_mark.gd` | Emblema vetorial desenhado em código |
| `scripts/network/server_entry.gd` | Dados de um servidor |
| `scripts/network/server_catalog.gd` | Carrega a lista de servidores |
| `config/servers.json` | Lista local de servidores |

## Servidores

A lista vem de `config/servers.json`. Cada item aceita:

```json
{
  "id": "unico",
  "nome": "Nome exibido",
  "regiao": "BR-Sul",
  "endereco": "127.0.0.1",
  "porta": 7000,
  "jogadores": 1,
  "max_jogadores": 8,
  "ping": 0,
  "versao": "0.1",
  "senha": false,
  "descricao": "Texto livre",
  "modo": "local"
}
```

- `modo: "local"` entra direto em `world/world.tscn`.
- `modo: "online"` tenta conectar por ENet em `endereco:porta` (timeout de 8 s).

Quando houver um backend, troque `ServerCatalog.carregar()` por uma consulta HTTP
mantendo o mesmo retorno (`Array[ServerEntry]`). O servidor escolhido é gravado em
`get_tree().set_meta("servidor_escolhido", {...})` antes de carregar o mundo.

## Conta Google

O menu reaproveita o autoload `Account` já existente (OAuth 2.0 + PKCE):

- configure `config/account.json` com `google_client_id` (veja
  `config/account.example.json`) ou defina `AETHRA_GOOGLE_CLIENT_ID`;
- a porta local de callback é 8976 (ajustável em `oauth_redirect_port`);
- sem Client ID, a interface informa o que falta e mantém o perfil local.

## Voltar a abrir direto no mundo

Durante o desenvolvimento, troque em `project.godot`:

```
run/main_scene="res://world/world.tscn"
```

## Testes

`tools/test_menu_screens.tscn` instancia as quatro telas e falha se alguma não
construir:

```
godot --headless --path . res://tools/test_menu_screens.tscn --quit-after 60
```

## Limitações atuais

- A logo é um emblema vetorial próprio (`assets/branding/logo_aethra.svg` +
  `logo_mark.gd`); uma logo oficial pode substituí-la.
- Os servidores online do JSON são exemplos até existir um backend real.
- O mundo ainda não tem spawner de jogadores para multiplayer; o modo online
  apenas estabelece a conexão de rede.
