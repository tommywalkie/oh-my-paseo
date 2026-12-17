# Architecture

[← Back to the README](../README.md) · [Français](architecture.fr.md)

This page explains what is built into the image, what is kept on volumes, and why the two are kept apart.

## The image in one picture

```
ghcr.io/getpaseo/paseo          Paseo daemon, CLI and web UI (no agents)
        │
        ▼
oh-my-paseo                     + agent CLIs, + tools, + optional toolchains
```

Paseo follows its own release cycle. You only rebuild the child image to pick up a new Paseo version or a new tool.

## What is installed, and where

| Tool | Role | Lives in | Its settings live in |
|---|---|---|---|
| Claude Code (`claude`) | Anthropic agent | image (`/usr/local`, npm global) | `~/.claude`, `~/.claude.json` |
| OpenCode (`opencode`) | Open-source agent | image (`/usr/local`, npm global) | `~/.config/opencode` |
| Mistral Vibe (`vibe`) | Mistral agent | image (`/opt/uv-tools`, `/opt/uv-python`) | `~/.vibe` |
| Oh My Pi (`omp`) | Terminal-first agent | image (`/usr/local/bin`) | `~/.omp` |
| GitHub CLI (`gh`) | GitHub from the terminal | image | `~/.config/gh` |
| `pnpm`, `uv` | JS and Python package managers | image | caches in `.stores` |
| `nvm` | Node version manager | image (`/opt/nvm`) | n/a |
| Rust *(optional)* | `rustup`, `cargo` | image (`/opt/rustup`, `/opt/cargo`) | n/a |
| .NET SDK *(optional)* | `dotnet` | image (`/opt/dotnet`) | NuGet cache in `.stores` |
| Godot *(optional)* | Headless engine (`godot`) | image (`/opt/godot`) | `~/.local/share/godot` (export templates) |

Git settings (`~/.gitconfig`, `~/.ssh`) also live in the home volume.

## Four zones, four lifetimes

| Zone | Mounted from | Holds | Lifetime |
|---|---|---|---|
| **Image** | n/a | Everything in the table above | Replaced at each update |
| **`/home/paseo`** | `home` volume | Agent configs, credentials and state, Paseo state | Keep it. It is the part you cannot rebuild |
| **`/home/paseo/.stores`** | `stores` volume | npm, pnpm, uv and NuGet caches, `XDG_CACHE_HOME` | Disposable. Deleting it only costs re-downloads |
| **`/workspace`** | `workspace` volume | Your code | Yours |

```
/home/paseo/.stores
├── npm-cache/         npm cache
├── pnpm-home/         pnpm global binaries (PNPM_HOME)
├── pnpm-store/        pnpm package store
├── uv-cache/          uv cache
├── nuget-packages/    NuGet cache (when .NET is installed)
└── cache/             XDG_CACHE_HOME
```

## Why tools are not under `/home/paseo`

A volume mounted on `/home/paseo` **hides whatever the image has at that path**. A bind mount is not filled from the image the way a fresh named volume is.

Anything installed under `/home/paseo` at build time therefore vanishes at runtime. That is why every tool that has to survive lives in `/opt` or `/usr/local`, and only disposable caches sit under `.stores`.

## What survives what

| Event | Agent configs | Caches | Tools |
|---|---|---|---|
| Container restart | ✅ | ✅ | ✅ |
| Container recreated (redeploy) | ✅ | ✅ | ✅ (from the image) |
| Image updated | ✅ | ✅ | Replaced by the new versions |
| Volumes deleted | ❌ | ❌ | ✅ |

> [!NOTE]
> **Node versions installed with `nvm` at runtime** (`nvm install --lts`) are written next to nvm in `/opt/nvm`, which is inside the image. They survive a restart but **not** a recreate. Reinstall them after a redeploy, or ask for a persisted `versions` folder if that becomes a nuisance.

## Agent credentials

Each agent signs in once, inside the container, and keeps its credentials in the home volume:

```bash
docker exec -it --user paseo paseo claude
```

Treat `/home/paseo` as sensitive: it can hold provider tokens and Paseo's private key.
