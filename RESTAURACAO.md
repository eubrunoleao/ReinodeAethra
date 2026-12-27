# Restauração do Reino de Aethra — a partir dos dois backups
# Repositório 1 (código): https://github.com/eubrunoleao/ReinodeAethra.git
# Repositório 2 (assets):   https://github.com/eubrunoleao/ReinodeAethra2.git
# Branch de backup: backup-completo-projeto

## Pré-requisitos
- Godot Engine 4.7.2 (ou 4.7.x)
- Git instalado
- Git LFS (opcional, recomendado para baixar assets binários)

## Passo a passo

### 1. Baixe o Repositório 1 (código, estrutura e documentação)
```bash
git clone https://github.com/eubrunoleao/ReinodeAethra.git Aethra
cd Aethra
git checkout backup-completo-projeto
```

### 2. Baixe o Repositório 2 (assets complementares)
```bash
cd ..
git clone https://github.com/eubrunoleao/ReinodeAethra2.git Aethra_Assets
cd Aethra_Assets
git checkout backup-completo-projeto
```

### 3. Mescle os assets na raiz do projeto principal
No Windows (PowerShell), dentro da pasta `Aethra_Assets`:
```powershell
Copy-Item -Recurse -Force assets\* ..\Aethra\assets\
Copy-Item -Recurse -Force animations\* ..\Aethra\animations\
```
No Linux/macOS:
```bash
cp -r assets/ animations/ ../Aethra/
```

### 4. (Opcional) Baixe arquivos grandes com Git LFS
Se o Repositório 2 usar Git LFS:
```bash
cd ../Aethra
git lfs install
git lfs pull
```

### 5. Abra no Godot
- Abra o Godot 4.7
- Clique em "Importar e construir" ou selecione a pasta `Aethra`
- Cena principal: `res://world/world.tscn`
- Pressione F5 para rodar

## Estrutura final esperada (res://)
```
Aethra/
  project.godot
  icon.svg
  README.md
  scripts/
  shaders/
  tools/
  docs/
  scenes/
  world/
  characters/
  addons/
  aethra/
  assets/          <-- do Repositório 2
  animations/      <-- do Repositório 2
```

## Verificação de integridade
Compare os SHA-256 dos arquivos baixados com os listados em MANIFESTO_BACKUP.md de cada repositório.

PowerShell:
```powershell
Get-ChildItem -Recurse -File | Get-FileHash -Algorithm SHA256 | Format-Table -AutoSize
```

Linux/macOS:
```bash
sha256sum -c MANIFESTO_BACKUP.md   (se houver arquivo de checksums)
```

## Solução de problemas
- "Cena principal não encontrada": verifique se project.godot aponta para res://world/world.tscn.
- Texturas/modelos ausentes (magenta ou branco): os assets do Repositório 2 não foram copiados para a raiz.
- Erro de importação de .glb/.fbx: certifique-se de que o Godot 4.7 esteja instalado e os plugins addons/ estejam presentes.
