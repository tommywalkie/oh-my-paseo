# oh-my-paseo

> 🇬🇧 [English version](README.md)

**oh-my-paseo** est une image Docker **enfant de [Paseo](https://github.com/getpaseo/paseo)** qui
embarque les CLIs agents et les toolchains de dev, pensée pour un déploiement self-hosté
(daemon Paseo, relay optionnel derrière un reverse proxy TLS).

L'image de base `ghcr.io/getpaseo/paseo` n'embarque **aucun** CLI agent : on les installe ici,
dans une image enfant, exactement comme recommandé par la doc Paseo.

## Contenu de l'image

| Outil | Rôle | Persistance |
|---|---|---|
| `vibe` (Mistral Vibe) | CLI agent Mistral | binaire dans la couche image, config `~/.vibe` |
| `claude` (Claude Code) | CLI agent Anthropic | npm global (lié à l'image), config `~/.claude` |
| `opencode` (OpenCode v2) | CLI agent open source | npm global (lié à l'image), config `~/.config/opencode` |
| `omp` (Oh My Pi) | CLI agent terminal-first | binaire dans la couche image, état `~/.omp` |
| `gh` | GitHub CLI | config `~/.config/gh` |
| `pnpm` | Package manager JS | store de paquets dans les stores |
| `uv` | Package manager Python (Astral) | cache + Pythons + tools dans les stores |
| `nvm` | Gestion de versions Node | dans les stores (les versions de Node sont installées à l'exécution via `nvm install --lts` : elles sont stockées dans le volume stores et survivent aux mises à jour de l'image) |
| `rustup` / `cargo` *(optionnel)* | Toolchain Rust | dans les stores |
| `dotnet` SDK *(optionnel)* | Toolchain .NET | SDK + packages NuGet dans les stores |
| `godot --headless` *(optionnel)* | Moteur de jeu (build headless) | binaire dans l'image, templates d'export `~/.local/share/godot` |

## Principe clé : les stores sur un volume

Tous les caches/stores de dépendances vivent sous `/home/paseo/.stores` :

```
/home/paseo/.stores
├── npm-cache/        # cache npm
├── pnpm-home/        # binaires pnpm (PNPM_HOME)
├── pnpm-store/       # store de paquets pnpm
├── uv-cache/         # cache uv
├── uv-python/        # interpréteurs Python téléchargés par uv
├── uv-tools/         # environnements `uv tool install`
├── nvm/              # NVM + versions de Node
├── cargo/  rustup/   # (si INSTALL_RUST=true)
├── dotnet/ nuget-packages/  # (si INSTALL_DOTNET=true)
└── cache/            # XDG_CACHE_HOME
```

Dans `docker-compose.yml`, ce chemin est monté depuis l'hôte :
`${DATA_DIR}/paseo/stores:/home/paseo/.stores`. On peut donc **mettre à jour l'image sans
perdre** les caches de dépendances, versions de Node, Pythons uv, etc.

## Configs et credentials des CLIs agents

Les configs et credentials des agents ne sont **pas** dans les stores : ils vivent dans le home
de l'utilisateur `paseo`, donc dans le volume `home` monté sur `/home/paseo` (lui aussi
persistant, indépendant des mises à jour de l'image) :

| CLI | Chemin de config / credentials | Volume |
|---|---|---|
| `vibe` | `~/.vibe/` | `home` |
| `claude` | `~/.claude/`, `~/.claude.json` | `home` |
| `opencode` | `~/.config/opencode/` | `home` |
| `omp` | `~/.omp/` | `home` |
| `gh` | `~/.config/gh/` | `home` |
| `git` | `~/.gitconfig`, `~/.ssh/` | `home` |
| `godot` | `~/.local/share/godot/` (templates d'export) | `home` |

En résumé : **`stores` = caches de dépendances** (remplaçables, volumineux),
**`home` = configs, credentials et état des agents** (à préserver absolument).
L'authentification de chaque agent se fait au premier run dans le conteneur.

## Build local

```bash
docker build -t oh-my-paseo:latest .
# Avec les toolchains optionnelles :
docker build \
  --build-arg INSTALL_RUST=true \
  --build-arg INSTALL_DOTNET=true \
  --build-arg INSTALL_GODOT=true \
  -t oh-my-paseo:latest .
```

### Épingler l'image de base par digest (recommandé en prod)

```bash
docker buildx imagetools inspect ghcr.io/getpaseo/paseo:latest | grep Digest

docker build \
  --build-arg PASEO_BASE_IMAGE=ghcr.io/getpaseo/paseo@sha256:<digest> \
  -t oh-my-paseo:latest .
```

Même principe pour le relay dans `docker-compose.yml` :
`ghcr.io/getpaseo/paseo-relay@sha256:<digest>`.

## Utilisation (compose)

```bash
cp .env.example .env   # renseigner PASEO_PASSWORD, DATA_DIR, RELAY_HOST, CERT_RESOLVER, GHCR_OWNER
docker compose up -d --build
```

Le daemon écoute sur le réseau interne ; l'UI web/relay passe par l'hôte public défini dans
`.env` (`RELAY_HOST`, Traefik + TLS). Côté client :

```bash
paseo project ls --host "${RELAY_HOST}:443"
```

## CI GitHub (`.github/workflows/build.yml`)

**Sur les pull requests (et toute branche hors `main`) : validation seule, aucune release**

- `hadolint` sur le Dockerfile + validation du schéma `docker compose config`,
- build sur **`linux/amd64` natif uniquement** (feedback rapide) avec `push: false` — l'image
  n'est jamais poussée sur GHCR et aucun tag n'est publié. Le multi-arch (amd64 + arm64)
  n'est construit qu'à la publication.

**Sur push vers `main`, tags `v*` ou déclenchement manuel : build + publication**

- build **multi-arch** `linux/amd64` + `linux/arm64`,
- push sur **GHCR** `ghcr.io/<owner>/<repo>`,
- tags automatiques : `sha-<commit-court>`, `latest` sur `main`, `vX.Y.Z` sur les tags semver.

Côté déploiement : `image: ghcr.io/<GHCR_OWNER>/oh-my-paseo:sha-<commit-court>`.

Build manuel avec toolchains optionnelles : `workflow_dispatch` expose les inputs
`install_rust`, `install_dotnet`, `install_godot` et `paseo_base_image`.

## Workspaces

Monter le workspace de projets sur `/workspace` (déjà dans le compose) : les agents y
travaillent, les diffs/PR restent gérables avec `gh`.

## Notes

- **Sécurité** : `PASEO_PASSWORD` obligatoire ; relay public en TLS uniquement
  (`PASEO_RELAY_PUBLIC_USE_TLS=true`), Traefik avec `CERT_RESOLVER` configuré.
- **Mises à jour** : ne rebuilder que l'image enfant (Paseo suit son propre cycle de release) ;
  les stores et le home sont préservés par les volumes.
