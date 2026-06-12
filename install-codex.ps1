$ErrorActionPreference = 'Stop'

$CodexNpmPackage = '@openai/codex'
$CcSwitchNpmPackage = 'ccswitch'

function Info($Message) { Write-Host "[info] $Message" -ForegroundColor Cyan }
function Warn($Message) { Write-Host "[warn] $Message" -ForegroundColor Yellow }
function Fail($Message) { throw $Message }
function Test-Command($Name) { return [bool](Get-Command $Name -ErrorAction SilentlyContinue) }

function Read-Default($Prompt, $Default) {
    $value = Read-Host "$Prompt [$Default]"
    if ([string]::IsNullOrWhiteSpace($value)) { return $Default }
    return $value.Trim()
}

function Read-SecretText($Prompt) {
    $secure = Read-Host $Prompt -AsSecureString
    $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
    try { return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr) }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
}

function Install-NodeJs {
    if (Test-Command node) {
        $version = (& node -v).Trim()
        $major = [int]($version.TrimStart('v').Split('.')[0])
        if ($major -ge 16) {
            Info "Node.js already installed: $version"
            return
        }
    }
    if (Test-Command winget) {
        winget install --id OpenJS.NodeJS.LTS -e --accept-package-agreements --accept-source-agreements
    } elseif (Test-Command choco) {
        choco install nodejs-lts -y
    } else {
        Fail "Install Node.js LTS first from https://nodejs.org, or install winget/choco, then re-run."
    }
    $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
    if (-not (Test-Command node)) { Fail 'node was not found after installation. Open a new terminal and re-run.' }
    if (-not (Test-Command npm)) { Fail 'npm was not found after installation. Open a new terminal and re-run.' }
    Info "node: $((& node -v).Trim())"
    Info "npm: $((& npm -v).Trim())"
}

function Install-GlobalNpm($PackageName) {
    try {
        npm list -g --depth=0 $PackageName *> $null
        if ($LASTEXITCODE -eq 0) { Info "$PackageName already installed."; return }
    } catch {}
    npm install -g $PackageName
}

function Write-CodexFiles($ProviderKind, $ModelProvider, $ProviderName, $BaseUrl, $ApiKey, $Model, $ReviewModel, $ReasoningEffort) {
    $codexHome = if ($env:CODEX_HOME) { $env:CODEX_HOME } else { Join-Path $HOME '.codex' }
    New-Item -ItemType Directory -Force -Path $codexHome | Out-Null
    $configFile = Join-Path $codexHome 'config.toml'
    $authFile = Join-Path $codexHome 'auth.json'
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    if (Test-Path $configFile) { Copy-Item $configFile "$configFile.bak.$stamp" -Force }
    if (Test-Path $authFile) { Copy-Item $authFile "$authFile.bak.$stamp" -Force }

    function TomlString($Value) { return ($Value | ConvertTo-Json -Compress) }
    $config = @"
model_provider = $(TomlString $ModelProvider)
model = $(TomlString $Model)
review_model = $(TomlString $ReviewModel)
model_reasoning_effort = $(TomlString $ReasoningEffort)
disable_response_storage = true
network_access = "enabled"
windows_wsl_setup_acknowledged = true

[model_providers.$ModelProvider]
name = $(TomlString $ProviderName)
base_url = $(TomlString $BaseUrl)
wire_api = "responses"
requires_openai_auth = true

[features]
goals = true
"@
    Set-Content -LiteralPath $configFile -Value $config -Encoding UTF8
    $auth = [ordered]@{ OPENAI_API_KEY = $ApiKey; api_key = $ApiKey; provider = $ProviderKind } | ConvertTo-Json -Depth 5
    Set-Content -LiteralPath $authFile -Value $auth -Encoding UTF8
    try {
        icacls $authFile /inheritance:r /grant:r "$env:USERNAME:F" | Out-Null
        icacls $configFile /inheritance:r /grant:r "$env:USERNAME:F" | Out-Null
    } catch { Warn "Could not tighten file permissions automatically: $($_.Exception.Message)" }
    Info "Wrote $configFile"
    Info "Wrote $authFile"
}

function Main {
    Info 'Codex CLI installer'
    Install-NodeJs
    Install-GlobalNpm $CodexNpmPackage
    Write-Host ''
    Write-Host 'Provider examples: openai, deepseek, openai-compatible'
    $providerKind = Read-Default 'Provider kind' 'openai'
    $modelProvider = Read-Default 'model_provider in config.toml' 'codex'
    $providerName = Read-Default 'Provider display name' 'OpenAI'
    $baseUrl = Read-Default 'Base URL' 'https://api.openai.com/v1'
    $model = Read-Default 'Model' 'gpt-5.5'
    $reviewModel = Read-Default 'Review model' $model
    $reasoningEffort = Read-Default 'Reasoning effort' 'xhigh'
    $apiKey = Read-SecretText 'API key'
    if ([string]::IsNullOrWhiteSpace($apiKey)) { Fail 'API key cannot be empty.' }
    if ($providerKind.ToLowerInvariant() -in @('deepseek', 'openai-compatible', 'compatible', 'custom', 'other')) {
        Info 'Installing ccswitch for compatibility-provider workflows...'
        try { Install-GlobalNpm $CcSwitchNpmPackage } catch { Warn "ccswitch install failed; continuing. $($_.Exception.Message)" }
    }
    Write-CodexFiles $providerKind $modelProvider $providerName $baseUrl $apiKey $model $reviewModel $reasoningEffort
    if (Test-Command node) { node -v }
    if (Test-Command npm) { npm -v }
    if (Test-Command codex) { codex --version }
    if (Test-Command ccswitch) { ccswitch --version }
    Info 'Starting Codex CLI...'
    codex
}

Main
