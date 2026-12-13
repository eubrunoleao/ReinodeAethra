# Sistema de configurações e conta — Aethra

Documento técnico do painel ESC → Configurações: gráficos, controles, áudio e conta
Google com salvamento do progresso.

## Arquitetura

| Peça | Arquivo | Responsabilidade |
|---|---|---|
| `Settings` (autoload) | `scripts/settings.gd` | Fonte única de verdade: valores, presets, persistência em `user://settings.cfg`, aplicação de janela/V-Sync/FPS/MSAA/escala e dos volumes. |
| `Graphics` (autoload) | `scripts/graphics_quality.gd` | Traduz as opções em parâmetros reais do mundo: ambiente, sol, sombras, streaming, vegetação, partículas, desempenho inteligente e resolução dinâmica. |
| `Account` (autoload) | `scripts/account/account_manager.gd` | Login Google, sessão persistida, perfil local e sincronização opcional com a nuvem. |
| `GoogleAuth` | `scripts/account/google_auth.gd` | OAuth 2.0 + OIDC, Authorization Code com PKCE, servidor loopback. |
| `CloudSave` | `scripts/account/cloud_save.gd` | Salvamento local versionado + transporte HTTP opcional. |
| `ProfileStore` | `scripts/account/profile_store.gd` | Serializa o progresso real do personagem (raça, classe, nível, XP, equipamentos…). |
| UI | `world/ui/pause_menu.gd`, `world/ui/settings_menu.gd`, `world/ui/performance_overlay.gd` | Menu ESC, abas e diagnóstico de FPS. |

O mundo se registra no `Graphics` (`register_world`) em vez de o autoload conhecer a cena,
evitando dependência circular. ChunkManager, SettlementStreamer e os VFX expõem métodos
pequenos de qualidade usados por ele.

## Gráficos

O preset **Mínimo** reaplica exatamente os valores que o projeto já usava (é a referência):
os valores-base do ambiente são capturados no registro, não escritos à mão. Os níveis
superiores só acrescentam o que o renderizador Forward+ atual suporta.

| Opção | Efeito real |
|---|---|
| Modo de janela / resolução | `DisplayServer.window_set_mode` / `window_set_size` (com confirmação de 10 s para reverter). |
| Escala de resolução interna | `Viewport.scaling_3d_scale` (0.5×–2×); a HUD é CanvasLayer e não é afetada. |
| V-Sync / limite de FPS | `DisplayServer.window_set_vsync_mode`, `Engine.max_fps`. |
| MSAA | `Viewport.msaa_3d` (desligado/2×/4×/8×). |
| Sombras | `DirectionalLight3D.shadow_enabled`, distância máxima, 2/4 splits, blend e `shadow_blur`; sombras de vegetação e das cidades em `ChunkManager`/`SettlementStreamer`. |
| Distância de visão | `WorldConfig.view_distance`/`unload_distance` + escala das faixas de LOD e do alcance da vegetação. |
| Densidade de vegetação | Multiplicador de instâncias por camada no `ChunkManager` (grama, flores, arbustos, árvores), sem remover espécies identitárias. |
| Partículas | `Graphics.particle_scale`, lido por `SpellVFX`, `VFX` e pelo blink do jogador. Efeitos de combate mantêm legibilidade nos níveis baixos. |
| SSAO / Glow / Neblina | Propriedades do `Environment` do mundo (intensidade base preservada). |

**Presets** (mínimo → ultra) em `Settings.PRESETS`: escala 100%→150%, MSAA 0→4×,
sombras 320 m→1024 m, visão 1536 m→2304 m, vegetação 1.0→1.8, partículas 1.0→1.8.

**Acessibilidade** (mesma aba, valores neutros no Mínimo):
- Escala da interface 75–150% via `Window.content_scale_factor`; o painel de pausa
  recalcula seu tamanho (`_layout_panel`) e as abas rolam, sem cortar conteúdo.
- Campo de visão (FOV) da câmera do jogador, brilho do mundo (`Environment`),
  anti-aliasing temporal (TAA) e "Reduzir movimento" (enfraquece o tremor de câmera).
- O diagnóstico (F3) inclui um gráfico dos últimos 90 frames e linha de 60 FPS.

**Desempenho inteligente** (`Graphics._update_smart`): amostra FPS a cada 2 s. Abaixo de
85% da meta por 3 amostras, reduz em passos (partículas → vegetação → sombras/distância) e
avisa no HUD via `auto_quality_changed`. Acima de 98% por 8 amostras, restaura um passo.
Nunca reduz visibilidade de elementos de combate/navegação.

**Resolução dinâmica** (opcional): ajusta `scaling_3d_scale` em passos de 0,05 a cada 2 s
entre 0,6× e a escala escolhida, para segurar o FPS.

**Diagnóstico (F3)**: FPS, tempo de frame, CPU, física, VRAM, RAM, draw calls, objetos,
escala 3D e indicador de estabilidade.

## Áudio

Dois barramentos independentes: `Music` e `SFX` (criados no `Settings` se não existirem).
Cada aba tem slider 0–100%, indicador numérico, botão de silenciar, pré-visualização
(tom gerado em memória no barramento certo) e restauração de padrões. O slider de música
nunca altera o de efeitos.

## Conta Google e salvamento em nuvem

Fluxo nativo implementado em `google_auth.gd`:

1. Gera `code_verifier`/`code_challenge` (S256) e `state`.
2. Abre o navegador do sistema no endpoint oficial do Google.
3. Recebe o retorno em `http://127.0.0.1:<porta>` (loopback), valida o `state`.
4. Troca o código por tokens sem client secret (cliente público + PKCE).
5. Decodifica o `id_token`, confere `aud`, `iss` e `exp`.
6. `Account` guarda a sessão e inicia a sincronização.

A senha do Google nunca é pedida ao jogador. A assinatura do `id_token` deve ser validada
pelo backend (JWKS do Google); o cliente só faz as checagens acima para estado/exibição.

### Configuração externa necessária

1. No Google Cloud Console, crie um OAuth Client do tipo **Desktop app**.
2. Copie `config/account.example.json` para `config/account.json` e preencha
   `google_client_id` (e `backend_url`, se houver servidor).
3. Alternativa por ambiente: `AETHRA_GOOGLE_CLIENT_ID`, `AETHRA_BACKEND_URL`,
   `AETHRA_OAUTH_PORT`.
4. Para a nuvem, o backend precisa implementar o contrato abaixo.

Sem Client ID, a aba Conta mostra o erro exato e nada é simulado. Sem backend, o progresso
continua salvo localmente e a interface informa "servidor de nuvem não configurado".

### Contrato do backend (quando existir)

```
GET {backend}/profile
  Authorization: Bearer <access_token Google>
  200 {"version": int, "updated_at": int, "data": {...}} | 404 | 401

PUT {backend}/profile
  Authorization: Bearer <access_token Google>
  {"version": int, "updated_at": int, "data": {...}}
  200 ... | 401 | 409 {"version": int, "data": {...}}   # conflito
```

Requisitos do servidor: validar o token com o Google, resolver a conta interna pelo `sub`
(nunca pelo e-mail), aplicar Row Level Security, validar versão monotônica, nível, XP,
atributos, itens e moedas. O cliente nunca é autoridade final.

### Conflitos e offline

- O arquivo local `user://profile.save` guarda `version`, `updated_at` e `data`.
- Se a nuvem tiver versão maior, a UI pede escolha: **Usar nuvem** ou **Manter local**
  (que grava versão acima da remota e reenvia). Nada é sobrescrito silenciosamente.
- Falha de rede mantém o local e mostra estado `offline`/`pendente`.
- Sessão expirada mostra aviso e pede novo login.

### Segurança e privacidade

- Nenhum client secret no executável.
- Escopo apenas `openid email profile`; nada de arquivos, contatos ou mensagens.
- A sessão é gravada cifrada em `user://account.session` com chave derivada da máquina.
  Isso é ofuscação, não cofre: em produção, usar o cofre de credenciais do SO.
- Configurações locais (`settings.cfg`) são separadas do progresso (`profile.save`).

## Progresso salvo

`ProfileStore` serializa: nome, raça, gênero, nível, XP, classe, subclasse e equipamentos
(armas, roupas e livros). Salvamento automático a cada 30 s, ao fechar a pausa e ao sair;
sincronização com a nuvem com espera de 30 s entre envios quando configurada.

## Testes

O ambiente atual permite rodar o projeto pelo Godot MCP. Checklist:
presets mínimo→ultra, resolução/tela cheia com reversão, V-Sync/FPS, sombras, distância,
vegetação, partículas, restauração de padrões, persistência após reiniciar, dois sliders de
áudio independentes, silenciar, prévia, abrir a aba Conta sem credenciais (deve informar),
salvar/carregar o progresso local e conflito de versões.

Já verificado com o Godot 4.7.2 rodando:
- Diagnóstico LSP sem erros nos scripts do sistema.
- Harness `tools/test_settings.tscn` (não depende do mundo): UI renderiza, preset Ultra
  aplica escala 1.5, partículas 1.8, sombra 1024 m e visão 2304 m; Mínimo restaura 320 m.
- Escala de interface 1.5 aplicada de fato (`content_scale_factor = 1.5`) e layout sem corte;
  TAA e brilho aplicados no viewport/ambiente.
- Persistência real: valores alterados sobrevivem ao reinício do jogo.
- Perfil local salvo e relido; estado da conta sem credenciais mostra erro explícito.
