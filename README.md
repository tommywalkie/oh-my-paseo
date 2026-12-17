<div align="center">

# oh-my-paseo

**[Paseo](https://github.com/getpaseo/paseo), ready to work: agent CLIs and dev toolchains included.**

English · [Français](README.fr.md)

</div>

---

Paseo's official Docker image runs the daemon and the web UI, but ships **no agent CLI**. oh-my-paseo is a thin child image on top of it, the way the Paseo docs recommend: it adds the agents you actually use, plus the tools they need to get work done.

It is built for self-hosting: one daemon and its relay behind a TLS reverse proxy, driven from a phone or a tablet.

```mermaid
flowchart LR
    C["📱 Phone / tablet / web"] -->|"wss :443"| T["Traefik (TLS)"]
    T --> R["paseo-relay"]
    D["Paseo daemon + agents<br/>(oh-my-paseo)"] -->|"internal ws"| R
```

## What's inside

| | |
|---|---|
| **Agents** | Claude Code · Codex · OpenCode · Oh My Pi · Mistral Vibe — each one selectable via a build argument (see [Build and CI](docs/build-and-ci.md)) |
| **Everyday tools** | `gh` · `pnpm` · `uv` · `nvm` · `git` · `python3` · `build-essential` |
| **Optional toolchains** | Rust · .NET SDK · Godot (headless), enabled with build arguments |

## Quick start

```bash
cp .env.example .env            # then fill in the variables below
docker compose up -d --build
```

Variables to fill in `.env`:

| ⚠ Variable | Purpose |
|---|---|
| `PASEO_PASSWORD` | Daemon password (required) |
| `DATA_DIR` | Host folder that holds the volumes |
| `RELAY_HOST` | Public hostname of the relay |
| `CERT_RESOLVER` | Name of your Traefik certificate resolver |
| `GHCR_OWNER` | GitHub account or organisation that publishes the image |

Then pair a device and sign in to your agents (the examples assume the container is named `paseo`):

```bash
docker exec -it --user paseo paseo paseo daemon pair   # prints a QR code to pair a phone or tablet
docker exec -it --user paseo paseo claude              # first sign-in of an agent
```

## Where things live

| Zone | Holds | Survives an image update |
|---|---|---|
| **Image** | Agent CLIs, toolchains, `vibe`, `omp` | Replaced with the new image |
| **`/home/paseo`** (volume) | Agent configs, credentials, state | ✅ |
| **`/home/paseo/.stores`** (volume) | Package caches only | ✅ (and safe to delete) |
| **`/workspace`** (volume) | Your projects | ✅ |

The reasoning behind this layout is explained in [Architecture](docs/architecture.md).

## Documentation

| Page | Read it to… |
|---|---|
| [Architecture](docs/architecture.md) | Understand what is baked into the image and what is persisted |
| [Deployment](docs/deployment.md) | Run the stack, pair devices, add more hosts, keep it secure |
| [Build and CI](docs/build-and-ci.md) | Build locally, pin versions, understand the GitHub pipeline |
