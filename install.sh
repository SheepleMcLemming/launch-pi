#!/usr/bin/env bash

set -euo pipefail

log() {
  printf '==> %s\n' "$*"
}

need_cmd() {
  command -v "$1" >/dev/null 2>&1
}

detect_os() {
  case "$(uname -s)" in
    Darwin*)
      echo "macos"
      ;;
    Linux*)
      echo "linux"
      ;;
    *)
      echo "unknown"
      ;;
  esac
}

# ------------------------------------------------------------------------------
# Linux Installation Functions
# ------------------------------------------------------------------------------

install_packages_linux() {
  if ! need_cmd apt-get; then
    log "Skipping apt packages (apt-get not found)"
    return
  fi

  log "Installing apt packages (git, curl, ripgrep, bubblewrap, etc.)"
  sudo apt-get update
  sudo DEBIAN_FRONTEND=noninteractive apt-get install -y \
    ca-certificates \
    curl \
    git \
    unzip \
    tar \
    ripgrep \
    bubblewrap \
    fd-find

  if ! need_cmd fd && need_cmd fdfind; then
    mkdir -p "${HOME}/.local/bin"
    ln -sf "$(command -v fdfind)" "${HOME}/.local/bin/fd"
    export PATH="${HOME}/.local/bin:${PATH}"
    log "Linked fdfind to ~/.local/bin/fd"
  fi
}

install_gh_linux() {
  if need_cmd gh; then
    log "GitHub CLI already installed ($(gh --version | head -n 1))"
    return
  fi

  if ! need_cmd apt-get; then
    log "Skipping gh installation (apt-get not found)"
    return
  fi

  log "Installing GitHub CLI (gh) via apt"
  # Setup GitHub CLI keyring and apt repository
  sudo mkdir -p -m 755 /etc/apt/keyrings
  local keyring="/etc/apt/keyrings/githubcli-archive-keyring.gpg"
  if [[ ! -f "$keyring" ]]; then
    curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg | sudo tee "$keyring" > /dev/null
    sudo chmod go+r "$keyring"
  fi
  echo "deb [arch=$(dpkg --print-architecture) signed-by=${keyring}] https://cli.github.com/packages stable main" | sudo tee /etc/apt/sources.list.d/github-cli.list > /dev/null
  sudo apt-get update
  sudo DEBIAN_FRONTEND=noninteractive apt-get install -y gh
}

# ------------------------------------------------------------------------------
# macOS Installation Functions
# ------------------------------------------------------------------------------

check_seatbelt_macos() {
  log "Verifying macOS Seatbelt (sandbox-exec)"
  if ! need_cmd sandbox-exec; then
    echo "Error: sandbox-exec (macOS Seatbelt) not found at /usr/bin/sandbox-exec" >&2
    exit 1
  fi
  log "macOS Seatbelt (sandbox-exec) is available"
}

install_packages_macos() {
  if ! need_cmd brew; then
    log "Homebrew (brew) not found. Please install Homebrew from https://brew.sh first."
    exit 1
  fi

  log "Installing macOS packages via brew (git, curl, ripgrep, fd, etc.)"
  NONINTERACTIVE=1 brew install \
    curl \
    git \
    ripgrep \
    fd

  check_seatbelt_macos
}

install_gh_macos() {
  if need_cmd gh; then
    log "GitHub CLI already installed ($(gh --version | head -n 1))"
    return
  fi

  if ! need_cmd brew; then
    log "Skipping gh installation (brew not found)"
    return
  fi

  log "Installing GitHub CLI (gh) via brew"
  NONINTERACTIVE=1 brew install gh
}

# ------------------------------------------------------------------------------
# Common Installation Functions
# ------------------------------------------------------------------------------

install_uv() {
  if need_cmd uv; then
    log "uv already installed ($(uv --version))"
    return
  fi

  log "Installing uv"
  curl -fsSL https://astral.sh/uv/install.sh | sh

  export PATH="${HOME}/.local/bin:${PATH}"
  if ! need_cmd uv; then
    echo "uv install finished but uv is not on PATH" >&2
    exit 1
  fi
}

install_fnm() {
  if need_cmd fnm; then
    log "fnm already installed ($(fnm --version))"
    return
  fi

  log "Installing fnm"
  curl -fsSL https://fnm.vercel.app/install | bash -s -- --skip-shell

  export PATH="${HOME}/.local/share/fnm:${PATH}"
  if ! need_cmd fnm; then
    echo "fnm install finished but fnm is not on PATH" >&2
    exit 1
  fi
}

setup_node() {
  install_fnm

  # shellcheck disable=SC1091
  eval "$(fnm env --shell bash)"

  log "Installing latest Node.js LTS"
  fnm install --lts
  fnm default lts-latest
  fnm use lts-latest

  if ! need_cmd node || ! need_cmd npm; then
    echo "Node.js/npm are not available after fnm setup" >&2
    exit 1
  fi

  log "Using Node.js $(node --version) and npm $(npm --version)"
}

install_pi() {
  log "Installing Pi coding agent"
  npm install -g --ignore-scripts @earendil-works/pi-coding-agent

  if ! need_cmd pi; then
    echo "pi install finished but pi is not on PATH" >&2
    exit 1
  fi

  log "Installing Pi extensions: pi-web-access, pi-reflag, pi-deepinfra"
  pi install npm:pi-web-access
  pi install npm:@piotr-oles/pi-reflag
  pi install npm:pi-deepinfra

  log "Installed Pi packages:"
  pi list || true
}

install_scripts() {
  log "Installing launch-pi and sync-settings scripts"
  local script_dir
  script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
  mkdir -p "${HOME}/.local/bin"

  for script in launch-pi sync-settings; do
    if [[ -f "${script_dir}/${script}" ]]; then
      chmod +x "${script_dir}/${script}"
      ln -sf "${script_dir}/${script}" "${HOME}/.local/bin/${script}"
      log "Linked ${script} to ~/.local/bin/${script}"
    else
      log "Warning: ${script} not found in ${script_dir}"
    fi
  done
}

run_sync_settings() {
  local script_dir
  script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
  if [[ -x "${script_dir}/sync-settings" ]]; then
    "${script_dir}/sync-settings"
  else
    log "Warning: sync-settings executable not found in ${script_dir}"
  fi
}

# ------------------------------------------------------------------------------
# Main Entry Point
# ------------------------------------------------------------------------------

main() {
  local os
  os="$(detect_os)"

  case "$os" in
    macos)
      log "Detected operating system: macOS"
      install_packages_macos
      install_gh_macos
      install_uv
      setup_node
      install_pi
      run_sync_settings
      install_scripts
      ;;
    linux)
      log "Detected operating system: Linux"
      install_packages_linux
      install_gh_linux
      install_uv
      setup_node
      install_pi
      run_sync_settings
      install_scripts
      ;;
    *)
      echo "Error: Unsupported operating system: $(uname -s)" >&2
      exit 1
      ;;
  esac

  log "Done!"
  log "Next steps:"
  log "  1. Edit ~/.pi-env.sh with your API keys (DeepInfra, Gemini, Exa, GitHub, etc.)"
  log "  2. Global settings are located at ~/.pi/agent/settings.json (template: settings.json)"
  log "  3. Global agent instructions are located at ~/.pi/agent/AGENTS.md (template: AGENTS.md)"
  if [[ "$os" == "macos" ]]; then
    log "  4. Run 'launch-pi <project-path>' to start the agent in an isolated Seatbelt sandbox"
  else
    log "  4. Run 'launch-pi <project-path>' to start the agent in an isolated bubblewrap sandbox"
  fi
}

main "$@"
