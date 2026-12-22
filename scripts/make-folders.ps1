# Creates the media/download folder layout under DATA_ROOT (read from ..\.env), and generates
# DOCKHAND_POSTGRES_PASSWORD in .env if it's empty.
# Run from the repo folder:  powershell -ExecutionPolicy Bypass -File scripts\make-folders.ps1
$ErrorActionPreference = "Stop"
$envFile = Join-Path $PSScriptRoot "..\.env"
if (-not (Test-Path $envFile)) { throw "No .env found. Copy .env.example to .env first." }
$lines = Get-Content $envFile

$line = $lines | Where-Object { $_ -match '^\s*DATA_ROOT\s*=' } | Select-Object -First 1
if (-not $line) { throw "DATA_ROOT is not set in .env" }
$root = ($line -split '=', 2)[1].Trim().Trim('"').Replace('/', '\')

$folders = @(
  "torrents\movies", "torrents\tv",
  "usenet\complete\movies", "usenet\complete\tv", "usenet\incomplete",
  "media\movies", "media\tv",
  "tdarr-cache"
)
foreach ($f in $folders) {
  $p = Join-Path $root $f
  New-Item -ItemType Directory -Force -Path $p | Out-Null
  Write-Host "ok  $p"
}

if ($lines -match '^\s*DOCKHAND_POSTGRES_PASSWORD\s*=\s*$') {
  $chars = [char[]]'abcdefghijkmnopqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789'
  $bytes = New-Object byte[] 32
  [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
  $pw = -join ($bytes | ForEach-Object { $chars[$_ % $chars.Length] })
  $lines = $lines -replace '^\s*DOCKHAND_POSTGRES_PASSWORD\s*=\s*$', "DOCKHAND_POSTGRES_PASSWORD=$pw"
  Set-Content -Path $envFile -Value $lines -Encoding ascii
  Write-Host "ok  generated DOCKHAND_POSTGRES_PASSWORD in .env (not shown)"
}
