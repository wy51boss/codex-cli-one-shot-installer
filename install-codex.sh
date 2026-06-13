#!/usr/bin/env bash
set -euo pipefail

NODE_MAJOR="${NODE_MAJOR:-22}"
CODEX_PACKAGE="${CODEX_PACKAGE:-@openai/codex}"
CCSWITCH_PACKAGE="${CCSWITCH_PACKAGE:-ccswitch}"

info() { printf '[info] %s\n' "$*"; }
warn() { printf '[warn] %s\n' "$*" >&2; }
fail() { printf '[error] %s\n' "$*" >&2; exit 1; }
has() { command -v "$1" >/dev/null 2>&1; }

ask() {
  local label="$1" default="${2:-}" value
  if [ -n "$default" ]; then
    read -r -p "$label [$default]: " value
    printf '%s' "${value:-$default}"
  else
    read -r -p "$label: " value
    printf '%s' "$value"
  fi
}

ask_secret() {
  local label="$1" value
  read -r -s -p "$label: " value
  printf '\n' >&2
  printf '%s' "$value"
}

json_string() {
  python3 -c 'import json,sys; print(json.dumps(sys.stdin.read()))'
}

sudo_run() {
  if [ "$(id -u)" -eq 0 ]; then
    "$@"
  elif has sudo; then
    sudo "$@"
  else
    fail "This command needs root. Install sudo or run as root: $*"
  fi
}

node_major() {
  node -v 2>/dev/null | sed -E 's/^v([0-9]+).*/\1/'
}

install_node_linux() {
  if has node && [ "$(node_major)" -ge 16 ]; then
    info "Node.js already installed: $(node -v)"
    return
  fi

  if has apt-get; then
    sudo_run apt-get update
    sudo_run apt-get install -y ca-certificates curl gnupg python3
    curl -fsSL "https://deb.nodesource.com/setup_${NODE_MAJOR}.x" | sudo_run bash -
    sudo_run apt-get install -y nodejs
  elif has dnf; then
    sudo_run dnf install -y nodejs npm python3
  elif has yum; then
    curl -fsSL "https://rpm.nodesource.com/setup_${NODE_MAJOR}.x" | sudo_run bash -
    sudo_run yum install -y nodejs python3
  elif has pacman; then
    sudo_run pacman -Sy --needed --noconfirm nodejs npm python
  elif has apk; then
    sudo_run apk add --no-cache nodejs npm python3
  else
    fail "Unsupported Linux package manager. Install Node.js >=16 and npm, then re-run."
  fi
}

install_node_macos() {
  if has node && [ "$(node_major)" -ge 16 ]; then
    info "Node.js already installed: $(node -v)"
    return
  fi
  has brew || fail "Homebrew is required on macOS. Install it from https://brew.sh, then re-run."
  brew install node python
}

install_node() {
  case "$(uname -s)" in
    Linux*) install_node_linux ;;
    Darwin*) install_node_macos ;;
    *) fail "Unsupported OS. Use install-codex.ps1 on Windows." ;;
  esac

  has node || fail "node is not available after installation."
  has npm || fail "npm is not available after installation."
  has python3 || fail "python3 is not available after installation."
  info "node $(node -v)"
  info "npm $(npm -v)"
}

install_npm_global() {
  local package_name="$1"
  if npm list -g --depth=0 "$package_name" >/dev/null 2>&1; then
    info "$package_name already installed"
    return
  fi

  if [ "$(id -u)" -eq 0 ] || npm prefix -g 2>/dev/null | grep -q "^$HOME"; then
    npm install -g "$package_name"
  elif has sudo; then
    sudo npm install -g "$package_name"
  else
    npm install -g "$package_name"
  fi
}

write_codex_config() {
  local provider_kind="$1"
  local model_provider="$2"
  local provider_name="$3"
  local base_url="$4"
  local api_key="$5"
  local model="$6"
  local review_model="$7"
  local reasoning_effort="$8"
  local codex_home="${CODEX_HOME:-$HOME/.codex}"
  local stamp

  mkdir -p "$codex_home"
  chmod 700 "$codex_home" 2>/dev/null || true
  stamp="$(date +%Y%m%d-%H%M%S)"

  local config_file="$codex_home/config.toml"
  local auth_file="$codex_home/auth.json"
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

  cat > "$config_file" <<EOF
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
EOF

  cat > "$auth_file" <<EOF
{
  "OPENAI_API_KEY": $j_key,
  "api_key": $j_key,
  "provider": $j_kind
}
EOF

  chmod 600 "$config_file" "$auth_file" 2>/dev/null || true
  info "Wrote $config_file"
  info "Wrote $auth_file"
}

main() {
  install_node
  install_npm_global "$CODEX_PACKAGE"

  printf '\n'
  local provider_kind model_provider provider_name base_url model review_model reasoning_effort api_key
  provider_kind="$(ask 'Provider kind (openai/deepseek/openai-compatible/custom)' 'openai')"
  model_provider="$(ask 'model_provider' 'codex')"
  provider_name="$(ask 'Provider display name' 'OpenAI')"
  base_url="$(ask 'Base URL' 'https://api.openai.com/v1')"
  model="$(ask 'Model' 'gpt-5.5')"
  review_model="$(ask 'Review model' "$model")"
  reasoning_effort="$(ask 'Reasoning effort' 'xhigh')"
  api_key="$(ask_secret 'API key')"
  [ -n "$api_key" ] || fail "API key cannot be empty."

  case "$(printf '%s' "$provider_kind" | tr '[:upper:]' '[:lower:]')" in
    deepseek|openai-compatible|compatible|custom|other)
      info "Installing ccswitch for compatibility-provider workflows"
      install_npm_global "$CCSWITCH_PACKAGE" || warn "ccswitch install failed; continuing"
      ;;
  esac

  write_codex_config "$provider_kind" "$model_provider" "$provider_name" "$base_url" "$api_key" "$model" "$review_model" "$reasoning_effort"

  info "Installed versions"
  node -v || true
  npm -v || true
  codex --version || true
  has ccswitch && ccswitch --version || true

  info "Starting Codex CLI"
  exec codex
}

main "$@"
