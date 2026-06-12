#!/usr/bin/env bash
set -euo pipefail

CODEX_NPM_PACKAGE="@openai/codex"
CCSWITCH_NPM_PACKAGE="ccswitch"
NODE_MAJOR="22"

info() { printf '[info] %s\n' "$*"; }
warn() { printf '[warn] %s\n' "$*" >&2; }
die() { printf '[error] %s\n' "$*" >&2; exit 1; }
need_cmd() { command -v "$1" >/dev/null 2>&1; }

prompt_default() {
  local prompt="$1" default="$2" value=""
  read -r -p "$prompt [$default]: " value
  printf '%s' "${value:-$default}"
}

prompt_secret() {
  local prompt="$1" value=""
  read -r -s -p "$prompt: " value
  printf '\n' >&2
  printf '%s' "$value"
}

json_string() {
  python3 -c 'import json,sys; print(json.dumps(sys.stdin.read()))'
}

run_sudo() {
  if [ "$(id -u)" -eq 0 ]; then
    "$@"
  elif need_cmd sudo; then
    sudo "$@"
  else
    die "This step needs root. Re-run as root or install sudo."
  fi
}

install_node_linux() {
  if need_cmd node; then
    local major
    major="$(node -v | sed -E 's/^v([0-9]+).*/\1/')"
    if [ "${major:-0}" -ge 16 ]; then
      info "Node.js already installed: $(node -v)"
      return
    fi
  fi

  if need_cmd apt-get; then
    run_sudo apt-get update
    run_sudo apt-get install -y ca-certificates curl gnupg python3
    curl -fsSL "https://deb.nodesource.com/setup_${NODE_MAJOR}.x" | run_sudo bash -
    run_sudo apt-get install -y nodejs
  elif need_cmd dnf; then
    run_sudo dnf install -y nodejs npm python3
  elif need_cmd yum; then
    curl -fsSL "https://rpm.nodesource.com/setup_${NODE_MAJOR}.x" | run_sudo bash -
    run_sudo yum install -y nodejs python3
  elif need_cmd pacman; then
    run_sudo pacman -Sy --needed --noconfirm nodejs npm python
  elif need_cmd apk; then
    run_sudo apk add --no-cache nodejs npm python3
  else
    die "Unsupported Linux package manager. Install Node.js >=16 and npm, then re-run."
  fi
}

install_node_macos() {
  if need_cmd node; then
    local major
    major="$(node -v | sed -E 's/^v([0-9]+).*/\1/')"
    if [ "${major:-0}" -ge 16 ]; then
      info "Node.js already installed: $(node -v)"
      return
    fi
  fi
  need_cmd brew || die "Homebrew is required on macOS. Install from https://brew.sh, then re-run."
  brew install node python
}

install_node() {
  case "$(uname -s)" in
    Linux*) install_node_linux ;;
    Darwin*) install_node_macos ;;
    *) die "Unsupported OS. Use install-codex.ps1 on Windows." ;;
  esac

  need_cmd node || die "node was not found after installation."
  need_cmd npm || die "npm was not found after installation."
  need_cmd python3 || die "python3 was not found after installation."
  info "node: $(node -v)"
  info "npm: $(npm -v)"
}

install_global_npm() {
  local package_name="$1"
  if npm list -g --depth=0 "$package_name" >/dev/null 2>&1; then
    info "$package_name already installed."
    return 0
  fi

  if [ "$(id -u)" -eq 0 ] || npm prefix -g 2>/dev/null | grep -q "^$HOME"; then
    npm install -g "$package_name"
  elif need_cmd sudo; then
    sudo npm install -g "$package_name"
  else
    npm install -g "$package_name"
  fi
}

write_codex_files() {
  local provider_kind="$1" model_provider="$2" provider_name="$3" base_url="$4"
  local api_key="$5" model="$6" review_model="$7" reasoning_effort="$8"
  local codex_home="${CODEX_HOME:-$HOME/.codex}"
  mkdir -p "$codex_home"
  chmod 700 "$codex_home" 2>/dev/null || true

  local config_file="$codex_home/config.toml"
  local auth_file="$codex_home/auth.json"
  local stamp
  stamp="$(date +%Y%m%d-%H%M%S)"
  [ -f "$config_file" ] && cp "$config_file" "$config_file.bak.$stamp"
  [ -f "$auth_file" ] && cp "$auth_file" "$auth_file.bak.$stamp"

  local j_provider j_name j_url j_model j_review j_effort j_key j_kind
  j_provider="$(printf '%s' "$model_provider" | json_string)"
  j_name="$(printf '%s' "$provider_name" | json_string)"
  j_url="$(printf '%s' "$base_url" | json_string)"
  j_model="$(printf '%s' "$model" | json_string)"
  j_review="$(printf '%s' "$review_model" | json_string)"
  j_effort="$(printf '%s' "$reasoning_effort" | json_string)"
  j_key="$(printf '%s' "$api_key" | json_string)"
  j_kind="$(printf '%s' "$provider_kind" | json_string)"

  cat > "$config_file" <<EOF_CONFIG
model_provider = $j_provider
model = $j_model
review_model = $j_review
model_reasoning_effort = $j_effort
disable_response_storage = true
network_access = "enabled"
windows_wsl_setup_acknowledged = true

[model_providers.$model_provider]
name = $j_name
base_url = $j_url
wire_api = "responses"
requires_openai_auth = true

[features]
goals = true
EOF_CONFIG

  cat > "$auth_file" <<EOF_AUTH
{
  "OPENAI_API_KEY": $j_key,
  "api_key": $j_key,
  "provider": $j_kind
}
EOF_AUTH

  chmod 600 "$config_file" "$auth_file" 2>/dev/null || true
  info "Wrote $config_file"
  info "Wrote $auth_file"
}

main() {
  info "Codex CLI installer"
  install_node
  install_global_npm "$CODEX_NPM_PACKAGE"

  printf '\nProvider examples: openai, deepseek, openai-compatible\n'
  local provider_kind model_provider provider_name base_url model review_model reasoning_effort api_key
  provider_kind="$(prompt_default 'Provider kind' 'openai')"
  model_provider="$(prompt_default 'model_provider in config.toml' 'codex')"
  provider_name="$(prompt_default 'Provider display name' 'OpenAI')"
  base_url="$(prompt_default 'Base URL' 'https://api.openai.com/v1')"
  model="$(prompt_default 'Model' 'gpt-5.5')"
  review_model="$(prompt_default 'Review model' "$model")"
  reasoning_effort="$(prompt_default 'Reasoning effort' 'xhigh')"
  api_key="$(prompt_secret 'API key')"
  [ -n "$api_key" ] || die "API key cannot be empty."

  case "$(printf '%s' "$provider_kind" | tr '[:upper:]' '[:lower:]')" in
    deepseek|openai-compatible|compatible|custom|other)
      info "Installing ccswitch for compatibility-provider workflows..."
      install_global_npm "$CCSWITCH_NPM_PACKAGE" || warn "ccswitch install failed; continuing."
      ;;
  esac

  write_codex_files "$provider_kind" "$model_provider" "$provider_name" "$base_url" "$api_key" "$model" "$review_model" "$reasoning_effort"
  node -v || true
  npm -v || true
  codex --version || true
  need_cmd ccswitch && ccswitch --version || true
  info "Starting Codex CLI..."
  exec codex
}

main "$@"
