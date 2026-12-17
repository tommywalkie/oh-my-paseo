# syntax=docker/dockerfile:1
#
# oh-my-paseo: child image of Paseo with agent CLIs + dev toolchains.
# The base image is overridable (pin by sha256 digest recommended in prod):
#   docker build --build-arg PASEO_BASE_IMAGE=ghcr.io/getpaseo/paseo@sha256:<digest> .

ARG PASEO_BASE_IMAGE=ghcr.io/getpaseo/paseo:latest
FROM ${PASEO_BASE_IMAGE}

# --- Build args: optional toolchains -----------------------------------------
ARG INSTALL_RUST=false
ARG INSTALL_DOTNET=false
ARG DOTNET_CHANNEL=10.0
ARG INSTALL_GODOT=false
ARG GODOT_VERSION=4.5.1-stable
ARG NVM_VERSION=v0.40.1

USER root
ENV DEBIAN_FRONTEND=noninteractive

# --- Dependency stores (mounted as a volume, survive image updates) -----------
ENV STORES_DIR=/home/paseo/.stores
RUN mkdir -p "${STORES_DIR}" \
    && chown -R paseo:paseo /home/paseo

ENV npm_config_cache=${STORES_DIR}/npm-cache \
    PNPM_HOME=${STORES_DIR}/pnpm-home \
    npm_config_store_dir=${STORES_DIR}/pnpm-store \
    UV_CACHE_DIR=${STORES_DIR}/uv-cache \
    UV_PYTHON_INSTALL_DIR=${STORES_DIR}/uv-python \
    UV_TOOL_DIR=${STORES_DIR}/uv-tools \
    UV_TOOL_BIN_DIR=${STORES_DIR}/uv-tools/bin \
    NVM_DIR=${STORES_DIR}/nvm \
    CARGO_HOME=${STORES_DIR}/cargo \
    RUSTUP_HOME=${STORES_DIR}/rustup \
    DOTNET_ROOT=${STORES_DIR}/dotnet \
    NUGET_PACKAGES=${STORES_DIR}/nuget-packages \
    DOTNET_CLI_TELEMETRY_OPTOUT=1 \
    DOTNET_NOLOGO=1 \
    XDG_CACHE_HOME=${STORES_DIR}/cache

# --- Base packages + GitHub CLI ------------------------------------------------
RUN apt-get update && apt-get install -y --no-install-recommends \
      bash \
      ca-certificates \
      curl \
      git \
      gnupg \
      jq \
      less \
      openssh-client \
      python3 \
      python3-pip \
      python3-venv \
      unzip \
      build-essential \
    && mkdir -p -m 755 /etc/apt/keyrings \
    && curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg \
       -o /etc/apt/keyrings/githubcli-archive-keyring.gpg \
    && chmod go+r /etc/apt/keyrings/githubcli-archive-keyring.gpg \
    && echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" \
       > /etc/apt/sources.list.d/github-cli.list \
    && apt-get update \
    && apt-get install -y --no-install-recommends gh \
    && rm -rf /var/lib/apt/lists/*

# --- PNPM (via the base image's node) ------------------------------------------
RUN npm install -g pnpm \
    && mkdir -p "${PNPM_HOME}"

# --- UV (Astral Python/package manager) ----------------------------------------
RUN curl -LsSf https://astral.sh/uv/install.sh | HOME=/home/paseo sh \
    && install -m 0755 /home/paseo/.local/bin/uv /usr/local/bin/uv \
    && rm -f /home/paseo/.local/bin/uv

# --- Mistral Vibe (installed with `uv tool`; binary copied into the image
# --- layer so the stores can be a plain bind mount) -----------------------------
RUN uv tool install mistral-vibe \
    && cp -L "${UV_TOOL_BIN_DIR}/vibe" /usr/local/bin/vibe \
    && chmod 0755 /usr/local/bin/vibe

# --- NVM (in the stores) ----------------------------------------------------------
# Only nvm itself is installed here; the first `nvm install --lts` happens at
# runtime and lands in the stores volume (keeps the image small and the CI disk usage low).
RUN mkdir -p "${NVM_DIR}" \
    && curl -fsSL "https://raw.githubusercontent.com/nvm-sh/nvm/${NVM_VERSION}/install.sh" \
      | NVM_DIR="${NVM_DIR}" bash \
    && printf '%s\n' \
         "export NVM_DIR=${STORES_DIR}/nvm" \
         '[ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh"' \
         > /etc/profile.d/nvm.sh

# --- Agent CLIs (npm global, tied to the image) ----------------------------------
RUN npm install -g \
      @anthropic-ai/claude-code \
      @opencode/cli

# --- Oh My Pi (OMP) ---------------------------------------------------------------
RUN PI_INSTALL_DIR=/usr/local/bin curl -fsSL https://omp.sh/install | sh

# --- Rust (optional) --------------------------------------------------------------
RUN if [ "${INSTALL_RUST}" = "true" ]; then \
      apt-get update && apt-get install -y --no-install-recommends pkg-config libssl-dev \
      && curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs \
         | RUSTUP_HOME="${RUSTUP_HOME}" CARGO_HOME="${CARGO_HOME}" sh -s -- -y --profile minimal --default-toolchain stable \
      && rm -rf /var/lib/apt/lists/*; \
    fi

# --- .NET SDK (optional) ------------------------------------------------------------
RUN if [ "${INSTALL_DOTNET}" = "true" ]; then \
      apt-get update && apt-get install -y --no-install-recommends libicu-dev \
      && curl -fsSL https://dot.net/v1/dotnet-install.sh -o /tmp/dotnet-install.sh \
      && bash /tmp/dotnet-install.sh --channel "${DOTNET_CHANNEL}" --install-dir "${DOTNET_ROOT}" \
      && rm -rf /var/lib/apt/lists/* /tmp/dotnet-install.sh; \
    fi

# --- Godot headless (optional) ------------------------------------------------------
RUN if [ "${INSTALL_GODOT}" = "true" ]; then \
      case "$(dpkg --print-architecture)" in \
        amd64) GODOT_ARCH=x86_64 ;; \
        arm64) GODOT_ARCH=aarch64 ;; \
        *) echo "Unsupported architecture for Godot: $(dpkg --print-architecture)" && exit 1 ;; \
      esac \
      && curl -fsSL "https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}/Godot_v${GODOT_VERSION}-stable_linux_headless.${GODOT_ARCH}.zip" -o /tmp/godot.zip \
      && unzip -q /tmp/godot.zip -d /usr/local/bin \
      && chmod +x /usr/local/bin/Godot_* \
      && rm -f /tmp/godot.zip; \
    fi

# --- Global config -------------------------------------------------------------------
RUN git config --system init.defaultBranch main \
    && git config --system --add safe.directory '*'

ENV PATH="${UV_TOOL_BIN_DIR}:${CARGO_HOME}/bin:${DOTNET_ROOT}:${PNPM_HOME}:/home/paseo/.local/bin:/usr/local/bin:${PATH}"

# --- Build-time verification ------------------------------------------------------------
RUN vibe --version \
    && claude --version \
    && opencode --version \
    && omp --version \
    && gh --version \
    && pnpm --version \
    && uv --version \
    && . "${NVM_DIR}/nvm.sh" && nvm --version

RUN if [ "${INSTALL_RUST}" = "true" ]; then cargo --version && rustc --version; fi \
    && if [ "${INSTALL_DOTNET}" = "true" ]; then dotnet --version; fi \
    && if [ "${INSTALL_GODOT}" = "true" ]; then godot --headless --version; fi

# --- Slim the image: drop the uv cache (installed tools keep working via hardlinks) --------
RUN uv cache clean

# --- Ownership + final user ---------------------------------------------------------------
RUN chown -R paseo:paseo "${STORES_DIR}" /home/paseo

USER paseo
WORKDIR /workspace
