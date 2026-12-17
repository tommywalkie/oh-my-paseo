# oh-my-paseo

> 🇫🇷 [Version française](README.fr.md)

**oh-my-paseo** is a Docker **child image of [Paseo](https://github.com/getpaseo/paseo)** that
bundles agent CLIs and dev toolchains, designed for self-hosted deployment (Paseo daemon,
optional relay behind a TLS reverse proxy).

The base image `ghcr.io/getpaseo/paseo` ships **no** agent CLI: they are installed here, in a
child image, exactly as recommended by the Paseo docs.

## Image contents

| Tool | Role | Persistence |
|---|---|---|
| `vibe` (Mistral Vibe) | Mistral agent CLI | binary in the image layer, config `~/.vibe` |
| `claude` (Claude Code) | Anthropic agent CLI | npm global (tied to the image), config `~/.claude` |
| `opencode` (OpenCode v2) | open-source agent CLI | npm global (tied to the image), config `~/.config/opencode` |
| `omp` (Oh My Pi) | terminal-first agent CLI | binary in the image layer, state `~/.omp` |
| `gh` | GitHub CLI | config `~/.config/gh` |
| `pnpm` | JS package manager | store in the stores dir |
| `uv` | Python package manager (Astral) | cache + Pythons + tools in the stores dir |
| `nvm` | Node version manager | in the stores dir (Node versions are installed at runtime with `nvm install --lts`, they land in the stores volume and persist across image updates) |
| `rustup` / `cargo` *(optional)* | Rust toolchain | in the stores dir |
| `dotnet` SDK *(optional)* | .NET toolchain | SDK + NuGet packages in the stores dir |
| `godot --headless` *(optional)* | game engine (headless build) | binary in the image layer, export templates `~/.local/share/godot` |

## Key principle: stores on a volume

All dependency caches/stores live under `/home/paseo/.stores`:

```
/home/paseo/.stores
├── npm-cache/        # npm cache
├── pnpm-home/        # pnpm binaries (PNPM_HOME)
├── pnpm-store/       # pnpm package store
├── uv-cache/         # uv cache
├── uv-python/        # Python interpreters downloaded by uv
├── uv-tools/         # `uv tool install` environments
├── nvm/              # NVM + Node versions
├── cargo/  rustup/   # (if INSTALL_RUST=true)
├── dotnet/ nuget-packages/  # (if INSTALL_DOTNET=true)
└── cache/            # XDG_CACHE_HOME
```

In `docker-compose.yml`, this path is bind-mounted from the host:
`${DATA_DIR}/paseo/stores:/home/paseo/.stores`. You can therefore **update the image without
losing** dependency caches, Node versions, uv Pythons, etc.

## Agent CLI configs and credentials

Agent configs and credentials are **not** in the stores: they live in the `paseo` user's home,
i.e. in the `home` volume mounted at `/home/paseo` (also persistent, independent of image updates):

| CLI | Config / credentials path | Volume |
|---|---|---|
| `vibe` | `~/.vibe/` | `home` |
| `claude` | `~/.claude/`, `~/.claude.json` | `home` |
| `opencode` | `~/.config/opencode/` | `home` |
| `omp` | `~/.omp/` | `home` |
| `gh` | `~/.config/gh/` | `home` |
| `git` | `~/.gitconfig`, `~/.ssh/` | `home` |
| `godot` | `~/.local/share/godot/` (export templates) | `home` |

In short: **`stores` = dependency caches** (replaceable, bulky), **`home` = configs, credentials
and agent state** (must be preserved). Each agent authenticates on first run inside the container.

## Local build

```bash
docker build -t oh-my-paseo:latest .
# With the optional toolchains:
docker build \
  --build-arg INSTALL_RUST=true \
  --build-arg INSTALL_DOTNET=true \
  --build-arg INSTALL_GODOT=true \
  -t oh-my-paseo:latest .
```

### Pinning the base image by digest (recommended in prod)

```bash
# Get the current digest of the base image
docker buildx imagetools inspect ghcr.io/getpaseo/paseo:latest | grep Digest

# Build with pin
docker build \
  --build-arg PASEO_BASE_IMAGE=ghcr.io/getpaseo/paseo@sha256:<digest> \
  -t oh-my-paseo:latest .
```

Same principle for the relay in `docker-compose.yml`:
`ghcr.io/getpaseo/paseo-relay@sha256:<digest>`.

## Usage (compose)

```bash
cp .env.example .env   # fill in PASEO_PASSWORD, DATA_DIR, RELAY_HOST, CERT_RESOLVER, GHCR_OWNER
docker compose up -d --build
```

The daemon listens on the internal network; the web UI / relay goes through the public host
defined in `.env` (`RELAY_HOST`, Traefik + TLS). From a client:

```bash
paseo project ls --host "${RELAY_HOST}:443"
```

## GitHub CI (`.github/workflows/build.yml`)

**On pull requests (and any non-main branch): validation only, no release**

- `hadolint` on the Dockerfile + `docker compose config` schema check,
- **build** on native `linux/amd64` only (fast feedback) with `push: false` — the image
  is never pushed to GHCR and no tag is published. Multi-arch (amd64 + arm64) is only
  built when publishing.

**On push to `main`, tags `v*`, or manual dispatch: build + publish**

- multi-arch build `linux/amd64` + `linux/arm64`,
- push to **GHCR** `ghcr.io/<owner>/<repo>`,
- automatic tags:
  - `sha-<short-commit>` → to pin exactly what is running,
  - `latest` on `main`,
  - `vX.Y.Z` on semver tags.

Deployment-side usage: set in the compose
`image: ghcr.io/<GHCR_OWNER>/oh-my-paseo:sha-<short-commit>`.

Manual build with optional toolchains: `workflow_dispatch` exposes the inputs
`install_rust`, `install_dotnet`, `install_godot` and `paseo_base_image`.

## Workspaces

Mount your project workspace on `/workspace` (already in the compose): agents work there,
and diffs/PRs stay manageable with `gh`.

## Notes

- **Security**: `PASEO_PASSWORD` is required; public relay over TLS only
  (`PASEO_RELAY_PUBLIC_USE_TLS=true`), Traefik with `CERT_RESOLVER` configured.
- **Updates**: only rebuild the child image (Paseo follows its own release cadence);
  stores and home are preserved by the volumes.
