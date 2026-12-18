# syntax=docker/dockerfile:1
#
# oh-my-paseo: child image of Paseo with agent CLIs + dev toolchains.
# The base image is overridable (pin by sha256 digest recommended in prod):
#   docker build --build-arg PASEO_BASE_IMAGE=ghcr.io/getpaseo/paseo@sha256:<digest> .
#
# Layout rule: everything that must survive a bind mount on /home/paseo lives in
# /opt or /usr/local (baked into the image). /home/paseo/.stores only holds
# caches that are created on demand at runtime and may be wiped safely.

ARG PASEO_BASE_IMAGE=ghcr.io/getpaseo/paseo:latest
FROM ${PASEO_BASE_IMAGE}

# --- Build args ------------------------------------------------------------------
# Agent CLIs, each individually selectable (default: all installed except Vibe,
# which is opt-in because its sdist build is slow):
ARG INSTALL_VIBE=false
ARG INSTALL_CLAUDE_CODE=true
ARG INSTALL_CODEX=true
ARG INSTALL_OPENCODE=true
ARG INSTALL_OMP=true
# Optional toolchains (default: not installed):
ARG INSTALL_RUST=false
ARG INSTALL_DOTNET=false
ARG DOTNET_CHANNEL=10.0
ARG INSTALL_GODOT=false
# Without the "-stable" suffix: it is added when building the file name.
ARG GODOT_VERSION=4.5.1
# Always installed regardless of args: gh, pnpm, uv, nvm
ARG NVM_VERSION=v0.40.1

SHELL ["/bin/bash", "-o", "pipefail", "-c"]

USER root
ENV DEBIAN_FRONTEND=noninteractive

# --- Persistent tool locations (in the image, outside /home/paseo) ----------------
ENV UV_TOOL_DIR=/opt/uv-tools \
    UV_TOOL_BIN_DIR=/opt/uv-tools/bin \
    UV_PYTHON_INSTALL_DIR=/opt/uv-python \
    NVM_DIR=/opt/nvm \
    CARGO_HOME=/opt/cargo \
    RUSTUP_HOME=/opt/rustup \
    DOTNET_ROOT=/opt/dotnet \
    DOTNET_CLI_TELEMETRY_OPTOUT=1 \
    DOTNET_NOLOGO=1

# --- Runtime caches (live under /home/paseo, created on demand, disposable) --------
ENV STORES_DIR=/home/paseo/.stores
ENV npm_config_cache=${STORES_DIR}/npm-cache \
    PNPM_HOME=${STORES_DIR}/pnpm-home \
    npm_config_store_dir=${STORES_DIR}/pnpm-store \
    UV_CACHE_DIR=${STORES_DIR}/uv-cache \
    NUGET_PACKAGES=${STORES_DIR}/nuget-packages \
    XDG_CACHE_HOME=${STORES_DIR}/cache

# --- Base packages + GitHub CLI (+ headers needed by the optional toolchains) ------
RUN pkgs="bash ca-certificates curl git gnupg jq less openssh-client python3 python3-pip python3-venv unzip build-essential"; \
    if [ "${INSTALL_RUST}" = "true" ]; then pkgs="$pkgs pkg-config libssl-dev"; fi; \
    if [ "${INSTALL_DOTNET}" = "true" ]; then pkgs="$pkgs libicu-dev"; fi; \
    apt-get update \
    # Pull security updates for the base OS packages (Debian CVEs reported by Trivy)
    && apt-get upgrade -y --no-install-recommends \
    && apt-get install -y --no-install-recommends $pkgs \
    && mkdir -p -m 755 /etc/apt/keyrings \
    && curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg \
       -o /etc/apt/keyrings/githubcli-archive-keyring.gpg \
    && chmod go+r /etc/apt/keyrings/githubcli-archive-keyring.gpg \
    && echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" \
       > /etc/apt/sources.list.d/github-cli.list \
    && apt-get update \
    && apt-get install -y --no-install-recommends gh \
    && rm -rf /var/lib/apt/lists/*

# --- PNPM (always) + agent CLIs via npm (each one is a build arg) -----------------
# NOTE: Paseo's docs install OpenCode as `opencode-ai`; `@opencode/cli` is kept
# because it was validated by the previous CI run (it provides `opencode`).
RUN npm install -g pnpm \
    && if [ "${INSTALL_CLAUDE_CODE}" = "true" ]; then npm install -g @anthropic-ai/claude-code; fi \
    && if [ "${INSTALL_CODEX}" = "true" ]; then npm install -g @openai/codex; fi \
    && if [ "${INSTALL_OPENCODE}" = "true" ]; then npm install -g @opencode/cli; fi \
    && npm cache clean --force

# --- UV (Astral Python/package manager) ---------------------------------------------
RUN curl -LsSf https://astral.sh/uv/install.sh | UV_INSTALL_DIR=/usr/local/bin UV_NO_MODIFY_PATH=1 sh

# --- Oh My Pi (OMP) ------------------------------------------------------------------
# The variable must be set for `sh` (after the pipe), not for `curl`.
RUN if [ "${INSTALL_OMP}" = "true" ]; then \
      curl -fsSL https://omp.sh/install | PI_INSTALL_DIR=/usr/local/bin sh; \
    fi

# --- Godot headless (optional; installed as root, binary is small enough) -----------
RUN if [ "${INSTALL_GODOT}" = "true" ]; then \
      case "$(dpkg --print-architecture)" in \
        amd64) GODOT_ARCH=x86_64 ;; \
        arm64) GODOT_ARCH=arm64 ;; \
        *) echo "Unsupported architecture for Godot: $(dpkg --print-architecture)" >&2; exit 1 ;; \
      esac \
      && GODOT_BIN="Godot_v${GODOT_VERSION}-stable_linux.${GODOT_ARCH}" \
      && curl -fsSL "https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable/${GODOT_BIN}.zip" -o /tmp/godot.zip \
      && mkdir -p /opt/godot \
      && unzip -q /tmp/godot.zip -d /opt/godot \
      && chmod +x "/opt/godot/${GODOT_BIN}" \
      && ln -s "/opt/godot/${GODOT_BIN}" /usr/local/bin/godot \
      && rm -f /tmp/godot.zip; \
    fi

# --- Global config ---------------------------------------------------------------------
RUN git config --system init.defaultBranch main \
    && git config --system --add safe.directory '*'

# --- Tool directories owned by paseo (empty, so no heavy chown) ------------------------
RUN install -d -o paseo -g paseo \
      /opt/uv-tools /opt/uv-python /opt/nvm /opt/cargo /opt/rustup /opt/dotnet \
    && chown -R paseo:paseo /home/paseo \
    && printf '%s\n' \
         "export NVM_DIR=/opt/nvm" \
         '[ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh"' \
         > /etc/profile.d/nvm.sh

# From here on, installs run as paseo: files are created with the right owner
# and no recursive chown (which duplicates whole layers) is needed.
USER paseo

# --- Mistral Vibe (venv + Python live in /opt, so a bind mount on /home/paseo is safe)
# UV_NO_CACHE: the uv cache is never written to a layer.
RUN if [ "${INSTALL_VIBE}" = "true" ]; then \
      UV_NO_CACHE=1 uv tool install mistral-vibe; \
    fi

# --- NVM (only nvm itself; `nvm install --lts` happens at runtime) ----------------------
# Node versions installed at runtime land in /opt/nvm and are lost when the
# container is recreated (they are not in a volume).
# NODE_VERSION= (empty, for this script only): the base image already sets
# NODE_VERSION (official node image), which nvm's install.sh would otherwise use to
# install a SECOND, duplicate Node — duplicating every npm line in Trivy reports.
# Paseo itself always runs on the base image's Node (/usr/local/bin via PATH).
RUN curl -fsSL "https://raw.githubusercontent.com/nvm-sh/nvm/${NVM_VERSION}/install.sh" \
    | PROFILE=/dev/null NODE_VERSION='' bash

# --- Rust (optional) ----------------------------------------------------------------------
RUN if [ "${INSTALL_RUST}" = "true" ]; then \
      curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs \
      | sh -s -- -y --no-modify-path --profile minimal --default-toolchain stable; \
    fi

# --- .NET SDK (optional) ---------------------------------------------------------------------
RUN if [ "${INSTALL_DOTNET}" = "true" ]; then \
      curl -fsSL https://dot.net/v1/dotnet-install.sh -o /tmp/dotnet-install.sh \
      && bash /tmp/dotnet-install.sh --channel "${DOTNET_CHANNEL}" --install-dir "${DOTNET_ROOT}" \
      && rm -f /tmp/dotnet-install.sh; \
    fi

ENV PATH="${UV_TOOL_BIN_DIR}:${CARGO_HOME}/bin:${DOTNET_ROOT}:${PNPM_HOME}:/home/paseo/.local/bin:${PATH}"

# --- Build-time verification --------------------------------------------------------------------
RUN if [ "${INSTALL_CLAUDE_CODE}" = "true" ]; then claude --version; fi \
    && if [ "${INSTALL_CODEX}" = "true" ]; then codex --version; fi \
    && if [ "${INSTALL_OPENCODE}" = "true" ]; then opencode --version; fi \
    && if [ "${INSTALL_OMP}" = "true" ]; then omp --version; fi \
    && gh --version \
    && pnpm --version \
    && uv --version \
    && . "${NVM_DIR}/nvm.sh" && nvm --version \
    && if [ "${INSTALL_VIBE}" = "true" ]; then vibe --version; fi \
    && if [ "${INSTALL_RUST}" = "true" ]; then cargo --version && rustc --version; fi \
    && if [ "${INSTALL_DOTNET}" = "true" ]; then dotnet --version; fi \
    && if [ "${INSTALL_GODOT}" = "true" ]; then godot --headless --version; fi

# Leave the image user as root: the Paseo base entrypoint needs root to prepare
# mounted volumes, then drops the daemon and the agents to `paseo` itself.
# hadolint ignore=DL3002
USER root
WORKDIR /workspace
