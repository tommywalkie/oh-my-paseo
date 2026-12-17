<div align="center">

# oh-my-paseo

**[Paseo](https://github.com/getpaseo/paseo), prêt à travailler : CLIs d'agents et toolchains de dev inclus.**

[English](README.md) · Français

</div>

---

L'image Docker officielle de Paseo fait tourner le daemon et l'interface web, mais **n'embarque aucun CLI d'agent**. oh-my-paseo est une image enfant, légère, construite par-dessus comme le recommande la doc de Paseo : elle ajoute les agents que vous utilisez vraiment, et les outils dont ils ont besoin pour travailler.

Elle est pensée pour l'auto-hébergement : un daemon et son relay derrière un reverse proxy TLS, pilotés depuis un téléphone ou une tablette.

```mermaid
flowchart LR
    C["📱 Téléphone / tablette / web"] -->|"wss :443"| T["Traefik (TLS)"]
    T --> R["paseo-relay"]
    D["Daemon Paseo + agents<br/>(oh-my-paseo)"] -->|"ws interne"| R
```

## Ce que contient l'image

| | |
|---|---|
| **Agents** | Claude Code · Codex · OpenCode · Oh My Pi · Mistral Vibe — chacun sélectionnable via un argument de build (voir [Build et CI](docs/build-and-ci.fr.md)) |
| **Outils du quotidien** | `gh` · `pnpm` · `uv` · `nvm` · `git` · `python3` · `build-essential` |
| **Toolchains optionnelles** | Rust · SDK .NET · Godot (headless), activées par des arguments de build |

## Démarrage rapide

```bash
cp .env.example .env            # puis renseigner les variables ci-dessous
docker compose up -d --build
```

Variables à renseigner dans `.env` :

| ⚠ À REMPLACER | Rôle |
|---|---|
| `PASEO_PASSWORD` | Mot de passe du daemon (obligatoire) |
| `DATA_DIR` | Dossier de l'hôte qui contient les volumes |
| `RELAY_HOST` | Nom d'hôte public du relay |
| `CERT_RESOLVER` | Nom de votre certresolver Traefik |
| `GHCR_OWNER` | Compte ou organisation GitHub qui publie l'image |

Ensuite, appairez un appareil et connectez vos agents (les exemples supposent que le conteneur s'appelle `paseo`) :

```bash
docker exec -it --user paseo paseo paseo daemon pair   # affiche un QR code pour appairer un téléphone ou une tablette
docker exec -it --user paseo paseo claude              # première connexion d'un agent
```

## Où vivent les choses

| Zone | Contenu | Survit à une mise à jour de l'image |
|---|---|---|
| **Image** | CLIs d'agents, toolchains, `vibe`, `omp` | Remplacée avec la nouvelle image |
| **`/home/paseo`** (volume) | Configs, identifiants et état des agents | ✅ |
| **`/home/paseo/.stores`** (volume) | Caches de paquets uniquement | ✅ (et supprimable sans risque) |
| **`/workspace`** (volume) | Vos projets | ✅ |

Les raisons de ce découpage sont détaillées dans [Architecture](docs/architecture.fr.md).

## Documentation

| Page | À lire pour… |
|---|---|
| [Architecture](docs/architecture.fr.md) | Comprendre ce qui est intégré à l'image et ce qui est persisté |
| [Déploiement](docs/deployment.fr.md) | Lancer la stack, appairer des appareils, ajouter des hôtes, la sécuriser |
| [Build et CI](docs/build-and-ci.fr.md) | Construire en local, épingler les versions, comprendre le pipeline GitHub |
