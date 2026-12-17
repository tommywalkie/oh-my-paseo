# Architecture

[← Retour au README](../README.fr.md) · [English](architecture.md)

Cette page décrit ce qui est intégré à l'image, ce qui est conservé sur des volumes, et pourquoi les deux sont séparés.

## L'image en un coup d'œil

```
ghcr.io/getpaseo/paseo          Daemon, CLI et interface web de Paseo (sans agents)
        │
        ▼
oh-my-paseo                     + CLIs d'agents, + outils, + toolchains optionnelles
```

Paseo suit son propre cycle de release. On ne reconstruit l'image enfant que pour récupérer une nouvelle version de Paseo ou un nouvel outil.

## Ce qui est installé, et où

| Outil | Rôle | Se trouve dans | Sa configuration se trouve dans |
|---|---|---|---|
| Claude Code (`claude`) | Agent Anthropic | image (`/usr/local`, npm global) | `~/.claude`, `~/.claude.json` |
| OpenCode (`opencode`) | Agent open source | image (`/usr/local`, npm global) | `~/.config/opencode` |
| Mistral Vibe (`vibe`) | Agent Mistral | image (`/opt/uv-tools`, `/opt/uv-python`) | `~/.vibe` |
| Oh My Pi (`omp`) | Agent orienté terminal | image (`/usr/local/bin`) | `~/.omp` |
| GitHub CLI (`gh`) | GitHub depuis le terminal | image | `~/.config/gh` |
| `pnpm`, `uv` | Gestionnaires de paquets JS et Python | image | caches dans `.stores` |
| `nvm` | Gestionnaire de versions de Node | image (`/opt/nvm`) | n/a |
| Rust *(optionnel)* | `rustup`, `cargo` | image (`/opt/rustup`, `/opt/cargo`) | n/a |
| SDK .NET *(optionnel)* | `dotnet` | image (`/opt/dotnet`) | cache NuGet dans `.stores` |
| Godot *(optionnel)* | Moteur headless (`godot`) | image (`/opt/godot`) | `~/.local/share/godot` (templates d'export) |

La configuration de Git (`~/.gitconfig`, `~/.ssh`) est elle aussi dans le volume home.

## Quatre zones, quatre durées de vie

| Zone | Montée depuis | Contient | Durée de vie |
|---|---|---|---|
| **Image** | n/a | Tout le tableau ci-dessus | Remplacée à chaque mise à jour |
| **`/home/paseo`** | volume `home` | Configs, identifiants et état des agents, état de Paseo | À conserver : c'est la seule partie impossible à reconstruire |
| **`/home/paseo/.stores`** | volume `stores` | Caches npm, pnpm, uv et NuGet, `XDG_CACHE_HOME` | Jetable : le supprimer ne coûte que des re-téléchargements |
| **`/workspace`** | volume `workspace` | Votre code | À vous |

```
/home/paseo/.stores
├── npm-cache/         cache npm
├── pnpm-home/         binaires globaux de pnpm (PNPM_HOME)
├── pnpm-store/        store de paquets pnpm
├── uv-cache/          cache uv
├── nuget-packages/    cache NuGet (si .NET est installé)
└── cache/             XDG_CACHE_HOME
```

## Pourquoi les outils ne sont pas sous `/home/paseo`

Un volume monté sur `/home/paseo` **masque tout ce que l'image contient à cet emplacement**. Un bind mount n'est pas rempli depuis l'image, contrairement à un volume nommé tout neuf.

Tout ce qui serait installé sous `/home/paseo` au moment du build disparaîtrait donc à l'exécution. C'est pourquoi chaque outil qui doit survivre vit dans `/opt` ou `/usr/local`, et seuls des caches jetables se trouvent sous `.stores`.

## Ce qui survit à quoi

| Événement | Configs des agents | Caches | Outils |
|---|---|---|---|
| Redémarrage du conteneur | ✅ | ✅ | ✅ |
| Conteneur recréé (redéploiement) | ✅ | ✅ | ✅ (depuis l'image) |
| Mise à jour de l'image | ✅ | ✅ | Remplacés par les nouvelles versions |
| Volumes supprimés | ❌ | ❌ | ✅ |

> [!NOTE]
> **Les versions de Node installées avec `nvm` à l'exécution** (`nvm install --lts`) sont écrites à côté de nvm, dans `/opt/nvm`, donc dans l'image. Elles survivent à un redémarrage mais **pas** à une recréation du conteneur. Réinstallez-les après un redéploiement, ou demandez un dossier `versions` persistant si cela devient pénible.

## Identifiants des agents

Chaque agent se connecte une seule fois, dans le conteneur, et garde ses identifiants dans le volume home :

```bash
docker exec -it --user paseo paseo claude
```

Considérez `/home/paseo` comme sensible : il peut contenir des jetons de fournisseurs et la clé privée de Paseo.
