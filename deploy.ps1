<#
.SYNOPSIS
  Copies the DCTWar mod into the game's DCTMods folder. Restart the game afterwards: mods load at game start.
.EXAMPLE
  .\deploy.ps1
  .\deploy.ps1 -GamePath "D:\SteamLibrary\steamapps\common\DataCenter Tycoon"
#>
param([string]$GamePath = 'C:\Program Files (x86)\Steam\steamapps\common\DataCenter Tycoon')
$ErrorActionPreference = 'Stop'

if (-not (Test-Path (Join-Path $GamePath 'AITycoon\Binaries\Win64\AITycoon-Win64-Shipping.exe'))) {
  throw "DataCenter Tycoon not found at '$GamePath'."
}
$src = Join-Path $PSScriptRoot 'DCTWar'
$dst = Join-Path $GamePath 'DCTMods\DCTWar'
New-Item -ItemType Directory -Force $dst | Out-Null
# config.json in the game folder holds the player's settings: never overwrite it.
# Subfolders (models/, buildables/) are copied too.
Get-ChildItem -Path $src -Recurse -File | Where-Object { $_.Name -ne 'config.json' } | ForEach-Object {
  $rel = $_.FullName.Substring($src.Length).TrimStart('\')
  $target = Join-Path $dst $rel
  New-Item -ItemType Directory -Force (Split-Path $target) | Out-Null
  Copy-Item $_.FullName $target -Force
}
Write-Host "DCTWar copied to $dst. Restart the game to load it."
