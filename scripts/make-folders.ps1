# Creates the media/download folder layout under DATA_ROOT (read from ..\.env).
# Run from the repo folder:  powershell -ExecutionPolicy Bypass -File scripts\make-folders.ps1
$ErrorActionPreference = "Stop"
$envFile = Join-Path $PSScriptRoot "..\.env"
if (-not (Test-Path $envFile)) { throw "No .env found. Copy .env.example to .env first." }
$line = Get-Content $envFile | Where-Object { $_ -match '^\s*DATA_ROOT\s*=' } | Select-Object -First 1
if (-not $line) { throw "DATA_ROOT is not set in .env" }
$root = ($line -split '=', 2)[1].Trim().Trim('"').Replace('/', '\')

$folders = @(
  "torrents\movies", "torrents\tv", "torrents\music",
  "usenet\complete\movies", "usenet\complete\tv", "usenet\complete\music", "usenet\incomplete",
  "media\movies", "media\tv", "media\music"
)
foreach ($f in $folders) {
  $p = Join-Path $root $f
  New-Item -ItemType Directory -Force -Path $p | Out-Null
  Write-Host "ok  $p"
}
