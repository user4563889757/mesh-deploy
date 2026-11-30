# ouro node installer for Windows. Usage:
#   irm https://raw.githubusercontent.com/user4563889757/mesh-deploy/master/install.ps1 | iex
#   .\install.ps1 [-Dir C:\ouro] [-Port 80] [-Storage 50GB] [-Join /ip4/IP/tcp/9096/p2p/ID]
[CmdletBinding()]
param(
  [string]$Dir = ".",
  [int]$Port = 80,
  [string]$Storage = "50GB",
  [string]$Join = ""
)
$ErrorActionPreference = "Stop"
$Repo = if ($env:MESH_REPO_URL) { $env:MESH_REPO_URL } else { "https://github.com/user4563889757/mesh-deploy.git" }
function Say($m) { Write-Host "  $m" }
function Die($m) { Write-Host "error: $m" -ForegroundColor Red; exit 1 }

Say "checking prerequisites"
if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
  Die "Docker Desktop is required: https://www.docker.com/products/docker-desktop/"
}
docker info *> $null
if ($LASTEXITCODE -ne 0) { Die "Docker Desktop is installed but not running. Start it, then re-run." }
docker compose version *> $null
if ($LASTEXITCODE -ne 0) { Die "Docker Compose v2 is required (bundled with Docker Desktop)." }
Say "docker ok"

New-Item -ItemType Directory -Force -Path $Dir | Out-Null
Set-Location $Dir
if (-not (Test-Path docker-compose.yml)) {
  Say "fetching ouro into $(Get-Location)"
  git clone --depth 1 $Repo . 2>&1 | Out-Null
  if ($LASTEXITCODE -ne 0) { Die "git clone failed; install git or pass -Dir to an existing checkout" }
}
if (-not (Test-Path .env)) {
  $bytes = New-Object byte[] 32
  [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
  $secret = ($bytes | ForEach-Object { $_.ToString("x2") }) -join ""
  $lines = @(
    "CLUSTER_SECRET=$secret",
    "MESH_HTTP_PORT=$Port",
    "MESH_STORAGE_MAX=$Storage",
    "MESH_GC_INTERVAL=21600"
  )
  Set-Content -Path .env -Value $lines -Encoding ASCII
  Say "wrote .env"
} else { Say "keeping existing .env" }

Say "starting services (first pull can take a few minutes)"
docker compose up -d
if ($LASTEXITCODE -ne 0) { Die "docker compose up failed" }
Say "waiting for the gateway"
$ok = $false
foreach ($i in 1..60) {
  try {
    $r = Invoke-WebRequest -Uri "http://127.0.0.1:$Port/healthz" -UseBasicParsing -TimeoutSec 3
    if ($r.StatusCode -eq 200) { $ok = $true; break }
  } catch { }
  Start-Sleep -Seconds 2
}
if ($ok) { Say "gateway is up" } else { Say "gateway did not answer yet: docker compose logs caddy" }

if ($Join) {
  Say "joining the swarm"
  $tmp = Join-Path $env:TEMP "ouro-service.json"
  docker compose cp "cluster:/data/ipfs-cluster/service.json" $tmp | Out-Null
  $cfg = Get-Content $tmp -Raw | ConvertFrom-Json
  $cfg.cluster.peer_addresses = @(@($cfg.cluster.peer_addresses) + $Join | Select-Object -Unique)
  $cfg | ConvertTo-Json -Depth 100 | Set-Content $tmp -Encoding UTF8
  docker compose cp $tmp "cluster:/data/ipfs-cluster/service.json" | Out-Null
  docker compose restart cluster | Out-Null
  Say "joined; peers converge in a few seconds"
}
Write-Host ""
Write-Host "ouro node ready."
Write-Host ""
Write-Host "  dashboard : docker compose ps"
Write-Host "  logs      : docker compose logs -f cluster"
Write-Host "  gateway   : http://127.0.0.1:$Port/ipfs/<cid>/"
Write-Host ""
Write-Host "Next: npx ouro-publish ./site"
Write-Host ""
