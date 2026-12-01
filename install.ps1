# Installs Glass Flood into Spicetify on Windows without Marketplace and applies it.
# Run it again after editing the theme. -NoApply copies the files without applying.
#
#   powershell -ExecutionPolicy Bypass -File .\install.ps1
param([switch]$NoApply)
$ErrorActionPreference = 'Stop'

$spicetify = Join-Path $env:LOCALAPPDATA 'spicetify\spicetify.exe'
if (-not (Test-Path $spicetify)) {
    $found = Get-Command spicetify -ErrorAction SilentlyContinue
    if (-not $found) { throw "Spicetify isn't installed. Get it from https://spicetify.app first." }
    $spicetify = $found.Source
}

$userdata = (& $spicetify path userdata | Select-Object -Last 1).Trim()
$theme = Join-Path $userdata 'Themes\GlassFlood'
New-Item -ItemType Directory -Force -Path $theme | Out-Null
foreach ($file in 'user.css', 'color.ini', 'theme.js') {
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot $file) -Destination $theme -Force
}

& $spicetify config current_theme GlassFlood color_scheme GlassFlood inject_css 1 replace_colors 1 inject_theme_js 1 | Out-Null
if ($LASTEXITCODE) { throw "spicetify config failed ($LASTEXITCODE)" }
Write-Output "Glass Flood copied to $theme"

if (-not $NoApply) {
    & $spicetify apply
    if ($LASTEXITCODE) { throw "spicetify apply failed ($LASTEXITCODE)" }
}
