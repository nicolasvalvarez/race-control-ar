# Empaquetador local para Windows (Content Manager ZIP + Checksum MD5)
# Uso: .\scripts\package.ps1 [-IncludePrivateProfile]
param(
  [switch]$IncludePrivateProfile
)

$ErrorActionPreference = "Stop"
$repoRoot = Split-Path -Parent $PSScriptRoot
$srcApp   = Join-Path $repoRoot "src\race_control_ar"
$manifest = Get-Content (Join-Path $srcApp "manifest.ini") -Raw
$verMatch = [regex]::Match($manifest, "(?m)^VERSION\s*=\s*(.+)$")
$version  = if ($verMatch.Success) { $verMatch.Groups[1].Value.Trim() } else { "0.1.0" }

$distDir  = Join-Path $repoRoot "dist"
$stage    = Join-Path $repoRoot "_stage_pkg"
$outZip   = Join-Path $distDir "RaceControlArgentina-v$version-CM.zip"

if (Test-Path $stage) { Remove-Item -Recurse -Force $stage }
New-Item -ItemType Directory -Path "$stage\apps\lua", $distDir -Force | Out-Null
Copy-Item -Path $srcApp -Destination "$stage\apps\lua\race_control_ar" -Recurse -Force

# Limpiar archivos privados/temporales del paquete público
Remove-Item "$stage\apps\lua\race_control_ar\logs\*.txt", "$stage\apps\lua\race_control_ar\logs\*.csv", "$stage\apps\lua\race_control_ar\logs\.gitkeep" -ErrorAction SilentlyContinue
if (-not $IncludePrivateProfile) {
  Remove-Item "$stage\apps\lua\race_control_ar\league_profile.ini" -ErrorAction SilentlyContinue
}

if (Test-Path $outZip) { Remove-Item -Force $outZip }
Compress-Archive -Path "$stage\*" -DestinationPath $outZip -Force
Remove-Item -Recurse -Force $stage

$zipInfo = Get-Item $outZip
$md5 = (Get-FileHash -Algorithm MD5 (Join-Path $srcApp "race_control_ar.lua")).Hash
Write-Host ("Paquete generado: {0} ({1} MB)" -f $zipInfo.FullName, [math]::Round($zipInfo.Length / 1MB, 2))
Write-Host ("MD5 (apps/lua/race_control_ar/race_control_ar.lua): {0}" -f $md5)
