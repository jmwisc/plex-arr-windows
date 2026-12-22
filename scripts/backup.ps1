# Backs up every app's settings (the Docker named volumes) to .\backups\<date>\ as .tar.gz files.
# Stops the stack first so the databases are consistent, then starts it again.
# Run from the repo folder:  powershell -ExecutionPolicy Bypass -File scripts\backup.ps1
$ErrorActionPreference = "Stop"
Set-Location (Join-Path $PSScriptRoot "..")
$dest = Join-Path (Get-Location) ("backups\" + (Get-Date -Format "yyyy-MM-dd_HHmm"))
New-Item -ItemType Directory -Force -Path $dest | Out-Null

$volumes = docker volume ls --format "{{.Name}}" | Where-Object { $_ -like "mediastack_*" }
if (-not $volumes) { throw "No mediastack_* volumes found. Has the stack been started?" }

docker compose stop
try {
  foreach ($v in $volumes) {
    docker run --rm -v "${v}:/src:ro" -v "${dest}:/dest" alpine tar czf "/dest/$v.tar.gz" -C /src .
    Write-Host "ok  $v"
  }
} finally {
  docker compose start
}
Write-Host "Backups in $dest. Copy them somewhere off this PC."

# Restore one volume (stack stopped):
#   docker run --rm -v mediastack_sonarr-config:/dst -v "C:\path\to\backups\DATE:/src" alpine sh -c "rm -rf /dst/* && tar xzf /src/mediastack_sonarr-config.tar.gz -C /dst"
