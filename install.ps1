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
$Ref = if ($env:MESH_REPO_REF) { $env:MESH_REPO_REF } else { "master" }
function Say($m) { Write-Host "  $m" }
function Die($m) { Write-Host "error: $m" -ForegroundColor Red; exit 1 }
function New-Hex([int]$Bytes) {
  $buf = New-Object byte[] $Bytes
  [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($buf)
  ($buf | ForEach-Object { $_.ToString("x2") }) -join ""
}
function Read-DotEnv($path) {
  $values = @{}
  if (Test-Path $path) {
    foreach ($line in Get-Content $path) {
      $line = $line.Trim()
      if (-not $line -or $line.StartsWith("#") -or -not $line.Contains("=")) { continue }
      $i = $line.IndexOf("=")
      $values[$line.Substring(0, $i)] = $line.Substring($i + 1)
    }
  }
  return $values
}

Say "checking prerequisites"
if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
  Die "Docker Desktop is required: https://www.docker.com/products/docker-desktop/"
}
docker info *> $null
if ($LASTEXITCODE -ne 0) { Die "Docker Desktop is installed but not running. Start it, then re-run." }
docker compose version *> $null
if ($LASTEXITCODE -ne 0) { Die "Docker Compose v2 is required (bundled with Docker Desktop)." }
Say "docker ok"

if (Get-Command Get-NetTCPConnection -ErrorAction SilentlyContinue) {
  foreach ($p in 443, 4001, 8080, 9094, 9096, $Port) {
    if (Get-NetTCPConnection -State Listen -LocalPort $p -ErrorAction SilentlyContinue) {
      Die "port $p is already in use"
    }
  }
  Say "ports free"
}

New-Item -ItemType Directory -Force -Path $Dir | Out-Null
Set-Location $Dir
if (-not (Test-Path docker-compose.yml)) {
  Say "fetching ouro into $(Get-Location)"
  git clone --depth 1 --branch $Ref $Repo . 2>&1 | Out-Null
  if ($LASTEXITCODE -ne 0) { Die "git clone failed; install git or pass -Dir to an existing checkout" }
}

$envPath = Join-Path (Get-Location) ".env"
if (-not (Test-Path $envPath)) {
  $lines = @(
    "CLUSTER_SECRET=$(New-Hex 32)",
    "MESH_HTTP_PORT=$Port",
    "MESH_DOMAIN=",
    "MESH_STORAGE_MAX=$Storage",
    "MESH_GC_INTERVAL=21600",
    "CLUSTER_USER=mesh",
    "CLUSTER_PASSWORD=$(New-Hex 24)"
  )
  [IO.File]::WriteAllText($envPath, (($lines -join "`n") + "`n"), (New-Object System.Text.UTF8Encoding($false)))
  Say "wrote .env (includes cluster REST credentials)"
} else { Say "keeping existing .env" }

# Yggdrasil needs /dev/net/tun, which Docker Desktop does not provide.
Say "yggdrasil disabled on Windows (no TUN device; compose profile not started)"

Say "starting services (first pull can take a few minutes)"
docker compose up -d
if ($LASTEXITCODE -ne 0) { Die "docker compose up failed" }

Say "waiting for the gateway"
$ok = $false
foreach ($i in 1..60) {
  try {
    $r = Invoke-WebRequest -Uri "http://127.0.0.1:$Port/healthz" -UseBasicParsing -TimeoutSec 3
    if ($r.StatusCode -eq 200) { $ok = $true; break }
  } catch {
    $code = 0
    if ($_.Exception.Response) { $code = $_.Exception.Response.StatusCode.value__ }
    if ($code -eq 308) { $ok = $true; break }
  }
  Start-Sleep -Seconds 2
}
if ($ok) { Say "gateway is up" } else { Say "gateway did not answer yet: docker compose logs caddy" }

Say "enabling cluster REST authentication"
$creds = Read-DotEnv $envPath
$authUser = $creds["CLUSTER_USER"]
$authPass = $creds["CLUSTER_PASSWORD"]
$cfgPath = Join-Path (Get-Location) "data/cluster/service.json"
if ($authUser -and $authPass -and (Test-Path $cfgPath)) {
  $cfg = Get-Content $cfgPath -Raw | ConvertFrom-Json
  if (-not $cfg.api) { $cfg | Add-Member -NotePropertyName api -NotePropertyValue ([pscustomobject]@{}) }
  if (-not $cfg.api.restapi) { $cfg.api | Add-Member -NotePropertyName restapi -NotePropertyValue ([pscustomobject]@{}) }
  $pair = [pscustomobject]@{ $authUser = $authPass }
  $cfg.api.restapi | Add-Member -NotePropertyName basic_auth_credentials -NotePropertyValue $pair -Force
  $json = $cfg | ConvertTo-Json -Depth 100
  [IO.File]::WriteAllText($cfgPath, $json, (New-Object System.Text.UTF8Encoding($false)))
  docker compose restart cluster | Out-Null
  Say "cluster REST requires basic auth (credentials in .env)"
} else {
  Say "cluster REST auth not enabled (start the stack once, then re-run)"
}

if ($Join) {
  Say "joining the swarm"
  $cfgPath = Join-Path (Get-Location) "data/cluster/service.json"
  if (-not (Test-Path $cfgPath)) { Die "cluster config not found; start the stack first" }
  $cfg = Get-Content $cfgPath -Raw | ConvertFrom-Json
  $cfg.cluster.peer_addresses = @(@($cfg.cluster.peer_addresses) + $Join | Select-Object -Unique)
  $json = $cfg | ConvertTo-Json -Depth 100
  [IO.File]::WriteAllText($cfgPath, $json, (New-Object System.Text.UTF8Encoding($false)))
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
