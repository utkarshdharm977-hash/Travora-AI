$ErrorActionPreference = "Stop"

$dockerExe = "C:\Program Files\Docker\Docker\Docker Desktop.exe"
$composeDir = Split-Path -Parent $MyInvocation.MyCommand.Path

Write-Host "1. Checking Docker Engine..." -ForegroundColor Cyan
$dockerReady = $false
try {
  docker ps | Out-Null
  if ($LASTEXITCODE -eq 0) { $dockerReady = $true }
} catch {}

if (-not $dockerReady) {
  if (Test-Path $dockerExe) {
    Write-Host "Starting Docker Desktop..." -ForegroundColor Yellow
    Start-Process $dockerExe
    for ($i = 0; $i -lt 30; $i++) {
      Start-Sleep -Seconds 3
      try {
        docker ps | Out-Null
        if ($LASTEXITCODE -eq 0) {
          $dockerReady = $true
          break
        }
      } catch {}
    }
  }
}

if (-not $dockerReady) {
  Write-Host "Docker Engine did not start in time. Open Docker Desktop manually and re-run this script." -ForegroundColor Red
  exit 1
}

Write-Host "2. Starting Evolution API containers..." -ForegroundColor Cyan
Push-Location $composeDir
docker compose up -d
Pop-Location

$cf = (Get-Command cloudflared -ErrorAction SilentlyContinue).Source
if (-not $cf) {
  $cf = @("C:\Program Files (x86)\cloudflared\cloudflared.exe", "C:\Program Files\cloudflared\cloudflared.exe") |
    Where-Object { Test-Path $_ } | Select-Object -First 1
}

if (-not $cf) {
  Write-Host "cloudflared not found! Install via: winget install -e --id Cloudflare.cloudflared" -ForegroundColor Red
  exit 1
}

Write-Host "3. Starting Cloudflare Quick Tunnel (copy the https://...trycloudflare.com URL into n8n)..." -ForegroundColor Green
& $cf tunnel --url http://localhost:8080
