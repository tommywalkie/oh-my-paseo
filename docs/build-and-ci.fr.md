# Build et CI

[← Retour au README](../README.fr.md) · [English](build-and-ci.md)

Comment construire l'image soi-même, épingler ce qu'elle contient, et comment GitHub la construit et la publie.

## Construire en local

```bash
docker build -t oh-my-paseo:latest .
```

Avec les toolchains optionnelles :

```bash
docker build \
  --build-arg INSTALL_RUST=true \
  --build-arg INSTALL_DOTNET=true \
  --build-arg INSTALL_GODOT=true \
  -t oh-my-paseo:latest .
```

### Arguments de build

| Argument | Défaut | Effet |
|---|---|---|
| `PASEO_BASE_IMAGE` | `ghcr.io/getpaseo/paseo:latest` | Image de base (à épingler par digest en production) |
| `INSTALL_VIBE` | `false` | Installe Mistral Vibe (opt-in : build source lent). Mettre `true` pour l'inclure |
| `INSTALL_CLAUDE_CODE` | `true` | Installe Claude Code. Mettre `false` pour l'ignorer |
| `INSTALL_CODEX` | `true` | Installe OpenAI Codex. Mettre `false` pour l'ignorer |
| `INSTALL_OPENCODE` | `true` | Installe OpenCode. Mettre `false` pour l'ignorer |
| `INSTALL_OMP` | `true` | Installe Oh My Pi. Mettre `false` pour l'ignorer |
| `INSTALL_RUST` | `false` | Installe `rustup` et `cargo` |
| `INSTALL_DOTNET` | `false` | Installe le SDK .NET |
| `DOTNET_CHANNEL` | `10.0` | Canal .NET à installer |
| `INSTALL_GODOT` | `false` | Installe Godot headless |
| `GODOT_VERSION` | `4.5.1` | Version de Godot, sans le suffixe `-stable` |
| `NVM_VERSION` | `v0.40.1` | Version de nvm |

### Épingler l'image de base

`latest` bouge, et votre cache de build avec. En production, épinglez le digest :

```bash
docker buildx imagetools inspect ghcr.io/getpaseo/paseo:latest | grep Digest

docker build \
  --build-arg PASEO_BASE_IMAGE=ghcr.io/getpaseo/paseo@sha256:<digest> \
  -t oh-my-paseo:latest .
```

⚠ À REMPLACER : `<digest>` par la valeur affichée par la première commande.

## Le pipeline GitHub

Le workflow se trouve dans `.github/workflows/build.yml`.

```mermaid
flowchart LR
    L["lint<br/>hadolint + compose"] --> A["build amd64<br/>(runner natif)"]
    L --> B["build arm64<br/>(runner natif)"]
    A --> M["merge<br/>manifest multi-arch"]
    B --> M
    M --> G["ghcr.io"]
```

Chaque architecture est construite sur un **runner natif** : pas d'émulation, donc l'arm64 prend à peu près autant de temps que l'amd64. Un dernier job assemble les deux images en un seul tag multi-arch.

| Déclencheur | Ce qui se passe |
|---|---|
| **Pull request, autres branches** | Lint, puis build natif des **deux architectures**. Rien n'est poussé, aucun tag n'est créé |
| **Push sur `main`, tag `v*`, lancement manuel** | Le même build, puis les deux images sont poussées et fusionnées en un tag sur GHCR |

Chaque job de build s'arrête au bout de 60 minutes : une étape bloquée fait échouer le run au lieu d'occuper un runner pendant des heures.

> [!NOTE]
> Le runner arm64 (`ubuntu-24.04-arm`) n'est gratuit que pour les dépôts publics. Sur un dépôt privé, ses minutes sont facturées.

### Tags et versions

| Tag | Quand |
|---|---|
| `sha-<commit-court>` | Toujours. À utiliser pour épingler exactement ce qui est déployé |
| `latest` | Sur `main` |
| `X.Y.Z` | Sur les tags semver `vX.Y.Z` |

Dans le compose : `image: ghcr.io/<GHCR_OWNER>/oh-my-paseo:sha-<commit-court>` (⚠ À REMPLACER : les deux valeurs entre chevrons).

### Lancement manuel

Le bouton *Run workflow* propose `paseo_base_image`, `install_rust`, `install_dotnet` et `install_godot`.

## Dépannage

- **Une étape se fige en arm64.** Reconstruisez cette couche avec une sortie détaillée. Pour Mistral Vibe, passez la ligne d'installation en `uv tool install -v mistral-vibe`. Une dépendance sans wheel arm64 est compilée depuis les sources, ce qui peut être très long. En attendant, construisez avec `INSTALL_VIBE=false`.
- **L'image se construit mais un outil manque à l'exécution.** Vérifiez qu'il est installé sous `/opt` ou `/usr/local`, et non sous `/home/paseo`. Voir [Architecture](architecture.fr.md#pourquoi-les-outils-ne-sont-pas-sous-homepaseo).
