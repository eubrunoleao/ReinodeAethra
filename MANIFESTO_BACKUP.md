# Manifesto de Backup — Repositório 1
# Reino de Aethra — Código, Estrutura e Documentação
# Repositório: https://github.com/eubrunoleao/ReinodeAethra.git
# Branch: backup-completo-projeto
# Gerado em: 2026-12-27
# Total de arquivos: 937

## Conteúdo deste repositório
- project.godot — configuração do motor Godot 4.7 (Forward+, Jolt Physics, D3D12)
- icon.svg — ícone do projeto
- README.md — documentação rápida de execução
- scripts/ — GDScript de configurações, qualidade gráfica, conta, animações
- shaders/ — shaders GDShader do projeto (sombrio, água, terreno, céu, magma, etc.)
- tools/ — ferramentas de diagnóstico, build e teste (check_scripts, test_*, audit_*)
- docs/ — WORLD_DESIGN.md, WEAPONS_DESIGN.md, ITEMS_DESIGN.md, COMBAT_DESIGN.md,
          PVP_IMPLEMENTATION.md, SETTINGS_SYSTEM.md, ASSET_CATALOG.md, kit_metrics.json,
          world_audit.json, grip_audit.txt, movimento e outros relatórios de auditoria
- scenes/ — cenas (.tscn) da galeria de personagens
- world/ — mundo, streaming de chunks, terreno, assentamentos, NPCs, combate,
          progressão, inventário, UI, jogadores
- characters/ — 12 cenas de personagens jogáveis (6 raças × 2 gêneros)
- shaders/ — materiais e shaders visuais
- addons/ — plugins do editor (godot_mcp_toolkit, vfx_library)
- aethra/ — subprojeto Godot aninhado (cópia de referência do projeto)
- opencode.jsonc, .mcp.json — configuração do OpenCode / MCP

## O que NÃO está aqui (está no Repositório 2)
- assets/packs/ — texturas, modelos 3D, materiais, roupas modulares, bestiário, nature, efeitos, animais
- animations/ — bibliotecas de animação UAL1 / UAL2 (incluindo variantes Root Motion)

## Como restaurar (veja RESTAURACAO.md)
1. Clone este repositório: git clone https://github.com/eubrunoleao/ReinodeAethra.git
2. Na mesma pasta, copie o conteúdo de assets/ e animations/ do Repositório 2.
3. Abra no Godot 4.7 com a cena principal res://world/world.tscn.

## Verificação de integridade
O arquivo CHECKSUMS.txt contém o SHA-256 de cada um dos 941 arquivos deste repositório.
Após baixar, compare com:
   Get-FileHash -Algorithm SHA256 <arquivo>   (PowerShell)
   sha256sum <arquivo>                        (Linux/macOS)
