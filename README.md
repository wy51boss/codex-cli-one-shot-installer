# Codex CLI One-Shot Installer

Install Node.js, install Codex CLI, generate `~/.codex/config.toml`, generate `~/.codex/auth.json`, and start `codex`.

## Linux, macOS, WSL

```bash
curl -fsSL https://raw.githubusercontent.com/YOUR_GITHUB_USER/codex-cli-one-shot-installer/main/install-codex.sh | bash
```

## Windows PowerShell

```powershell
powershell -ExecutionPolicy Bypass -NoProfile -Command "iwr https://raw.githubusercontent.com/YOUR_GITHUB_USER/codex-cli-one-shot-installer/main/install-codex.ps1 -UseBasicParsing | iex"
```

## What It Asks

- `Provider kind`: `openai`, `deepseek`, `openai-compatible`, `custom`, or `other`.
- `model_provider`: defaults to `codex`.
- `Provider display name`: defaults to `OpenAI`.
- `Base URL`: written to `base_url`.
- `Model`: defaults to `gpt-5.5`.
- `Review model`: defaults to the model value.
- `Reasoning effort`: defaults to `xhigh`.
- `API key`: written to `auth.json`; input is hidden.

When `Provider kind` is `deepseek`, `openai-compatible`, `compatible`, `custom`, or `other`, the installer also tries to install `ccswitch`.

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

Existing `config.toml` and `auth.json` are backed up with timestamped `.bak.*` suffixes before being overwritten.
