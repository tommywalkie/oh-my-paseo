# Build and CI

[← Back to the README](../README.md) · [Français](build-and-ci.fr.md)

How to build the image yourself, pin what goes into it, and how GitHub builds and publishes it.

## Build locally

```bash
docker build -t oh-my-paseo:latest .
```

With the optional toolchains:

```bash
docker build \
  --build-arg INSTALL_RUST=true \
  --build-arg INSTALL_DOTNET=true \
  --build-arg INSTALL_GODOT=true \
  -t oh-my-paseo:latest .
```

### Build arguments

| Argument | Default | Effect |
|---|---|---|
| `PASEO_BASE_IMAGE` | `ghcr.io/getpaseo/paseo:latest` | Base image (pin it by digest in production) |
| `INSTALL_VIBE` | `false` | Install Mistral Vibe (opt-in: slow source build). Set `true` to include it |
| `INSTALL_CLAUDE_CODE` | `true` | Install Claude Code. Set `false` to skip it |
| `INSTALL_CODEX` | `true` | Install OpenAI Codex. Set `false` to skip it |
| `INSTALL_OPENCODE` | `true` | Install OpenCode. Set `false` to skip it |
| `INSTALL_OMP` | `true` | Install Oh My Pi. Set `false` to skip it |
| `INSTALL_RUST` | `false` | Install `rustup` and `cargo` |
| `INSTALL_DOTNET` | `false` | Install the .NET SDK |
| `DOTNET_CHANNEL` | `10.0` | .NET channel to install |
| `INSTALL_GODOT` | `false` | Install Godot headless |
| `GODOT_VERSION` | `4.5.1` | Godot version, without the `-stable` suffix |
| `NVM_VERSION` | `v0.40.1` | nvm version |

### Pin the base image

`latest` moves, and so does your build cache. For production, pin the digest:

```bash
docker buildx imagetools inspect ghcr.io/getpaseo/paseo:latest | grep Digest

docker build \
  --build-arg PASEO_BASE_IMAGE=ghcr.io/getpaseo/paseo@sha256:<digest> \
  -t oh-my-paseo:latest .
```

⚠ REPLACE `<digest>` with the value printed by the first command.

## The GitHub pipeline

The workflow lives in `.github/workflows/build.yml`.

```mermaid
flowchart LR
    L["lint<br/>hadolint + compose"] --> A["build amd64<br/>(native runner)"]
    L --> B["build arm64<br/>(native runner)"]
    A --> M["merge<br/>multi-arch manifest"]
    B --> M
    M --> G["ghcr.io"]
```

Each architecture is built on a **native runner**: no emulation, so arm64 takes about as long as amd64. A last job assembles both images into one multi-arch tag.

| Trigger | What happens |
|---|---|
| **Pull request, other branches** | Lint, then a native build of **both architectures**. Nothing is pushed, no tag is created |
| **Push to `main`, tag `v*`, manual run** | The same build, then both images are pushed and merged into one tag on GHCR |

Every build job stops after 60 minutes, so a stuck step fails the run instead of holding a runner for hours.

> [!NOTE]
> The arm64 runner (`ubuntu-24.04-arm`) is free for public repositories only. On a private repository its minutes are billed.

### Tags and versions

| Tag | When |
|---|---|
| `sha-<short-commit>` | Always. Use it to pin exactly what is deployed |
| `latest` | On `main` |
| `X.Y.Z` | On semver tags `vX.Y.Z` |

In the compose file: `image: ghcr.io/<GHCR_OWNER>/oh-my-paseo:sha-<short-commit>` (⚠ REPLACE both placeholders).

### Manual run

The *Run workflow* button offers `paseo_base_image`, `install_rust`, `install_dotnet` and `install_godot`.

## Troubleshooting

- **A step hangs on arm64.** Rebuild that layer with verbose output. For Mistral Vibe, change the install line to `uv tool install -v mistral-vibe`. A dependency without an arm64 wheel gets compiled from source, which can take very long. As a workaround, build with `INSTALL_VIBE=false`.
- **The image builds but a tool is missing at runtime.** Check that it is installed under `/opt` or `/usr/local`, not under `/home/paseo`. See [Architecture](architecture.md#why-tools-are-not-under-homepaseo).
