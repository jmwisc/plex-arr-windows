# Gets your NordLynx (WireGuard) private key from NordVPN and writes it into ..\.env
# as NORDVPN_PRIVATE_KEY, without showing it on screen.
#
# First create an access token: https://my.nordaccount.com > NordVPN > "Set up NordVPN manually"
# > "Generate new token" (a 30-day token is fine; the key keeps working after it expires).
#
# Run from the repo folder:  powershell -ExecutionPolicy Bypass -File scripts\get-nordvpn-key.ps1
$ErrorActionPreference = "Stop"
$envFile = Join-Path $PSScriptRoot "..\.env"
if (-not (Test-Path $envFile)) { throw "No .env found. Copy .env.example to .env first." }

$secure = Read-Host "Paste your NordVPN access token (input hidden)" -AsSecureString
$token = [Runtime.InteropServices.Marshal]::PtrToStringBSTR([Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure))
$basic = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes("token:$token"))
$resp = Invoke-RestMethod -Uri "https://api.nordvpn.com/v1/users/services/credentials" -Headers @{ Authorization = "Basic $basic" }
$key = $resp.nordlynx_private_key
if (-not $key) { throw "NordVPN didn't return a key. Check the token (and that the subscription is active)." }

$lines = Get-Content $envFile
if ($lines -match '^\s*NORDVPN_PRIVATE_KEY\s*=') {
  $lines = $lines -replace '^\s*NORDVPN_PRIVATE_KEY\s*=.*$', "NORDVPN_PRIVATE_KEY=$key"
} else {
  $lines += "NORDVPN_PRIVATE_KEY=$key"
}
Set-Content -Path $envFile -Value $lines -Encoding ascii
Write-Host "NORDVPN_PRIVATE_KEY written to .env (not shown)."
