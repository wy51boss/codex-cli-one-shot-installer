# Codex CLI One-Shot Installer

This repository provides three things:

- Install Node.js as the runtime foundation.
- Install Codex CLI with npm.
- Generate `~/.codex/config.toml` and `~/.codex/auth.json` from a user-provided API base URL and API key, then start `codex`.

The scripts also try to install `ccswitch` when the user selects `deepseek`, `openai-compatible`, `compatible`, `custom`, or `other` as the provider kind.

## Linux, macOS, WSL

```bash
curl -fsSL https://raw.githubusercontent.com/wy51boss/codex-cli-one-shot-installer/main/install-codex.sh | bash
```

## Windows PowerShell

```powershell
powershell -ExecutionPolicy Bypass -NoProfile -Command "iwr https://raw.githubusercontent.com/wy51boss/codex-cli-one-shot-installer/main/install-codex.ps1 -UseBasicParsing | iex"
```

## Interactive Inputs

The installer prompts for:

- `Provider kind`: defaults to `openai`; use `deepseek` or `openai-compatible` for compatibility providers.
- `model_provider`: defaults to `codex`.
- `Provider display name`: defaults to `OpenAI`.
- `Base URL`: defaults to `https://api.openai.com/v1`.
- `Model`: defaults to `gpt-5.5`.
- `Review model`: defaults to the model value.
- `Reasoning effort`: defaults to `xhigh`.
- `API key`: hidden input, written to `auth.json`.

Existing `config.toml` and `auth.json` are backed up with timestamped `.bak.*` suffixes before being overwritten.

## Generated config.toml

```toml
model_provider = "codex"
model = "gpt-5.5"
review_model = "gpt-5.5"
model_reasoning_effort = "xhigh"
disable_response_storage = true
network_access = "enabled"
windows_wsl_setup_acknowledged = true

[model_providers.codex]
name = "OpenAI"
base_url = "https://api.openai.com/v1"
wire_api = "responses"
requires_openai_auth = true

[features]
goals = true
```
