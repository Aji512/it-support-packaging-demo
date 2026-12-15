<#
.SYNOPSIS
    Assemble le package d'une appli a partir des scripts VALIDES (branche main) et de l'installeur
    stocke sur le partage, puis cree le .intunewin.

.DESCRIPTION
    Version de DEMO : -InstallerRoot et -OutputRoot sont des dossiers locaux qui jouent le role du partage.

    LIT    : apps/<App>/ dans le depot ; l'installeur dans <InstallerRoot>\<App>\<version>\<fichier>
    ECRIT  : <OutputRoot>\<App>\<version>\  (install.ps1, uninstall.ps1, installeur, PUBLISHED.json)
             et le .intunewin dans <OutputRoot>\<App>\ si -IntuneWinAppUtil est fourni.
    Ne touche ni a GitHub ni a Intune. L'upload dans Intune reste manuel.

.PARAMETER App
    Nom du dossier de l'appli dans apps/ (ex. demo-7zip).

.PARAMETER InstallerRoot
    Dossier qui contient les installeurs, ranges en <App>\<version>\ (en vrai : le partage).

.PARAMETER OutputRoot
    Dossier de sortie. Par defaut : _publish a la racine du depot (ignore par Git).

.PARAMETER IntuneWinAppUtil
    Chemin vers IntuneWinAppUtil.exe. Sans lui, le script affiche seulement la commande a lancer.

.PARAMETER AllowDirty
    Autorise des modifications locales non commitees (pour un test uniquement).

.EXAMPLE
    .\tools\Publish-Package.ps1 -App demo-7zip -InstallerRoot C:\DemoPartage -IntuneWinAppUtil C:\Outils\IntuneWinAppUtil.exe
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)] [string] $App,
    [Parameter(Mandatory = $true)] [string] $InstallerRoot,
    [string] $OutputRoot = (Join-Path (Join-Path $PSScriptRoot '..') '_publish'),
    [string] $IntuneWinAppUtil,
    [switch] $AllowDirty
)
$ErrorActionPreference = 'Stop'

$repo   = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$appDir = Join-Path (Join-Path $repo 'apps') $App
if (-not (Test-Path $appDir)) { throw "Appli introuvable : apps/$App" }

# ---------------------------------------------------------------------------------------------
# 1. On ne publie que la version relue et validee : branche main, a jour, sans modif locale
# ---------------------------------------------------------------------------------------------
$commit = 'inconnu (git absent)'
if (Get-Command git -ErrorAction SilentlyContinue) {
    Push-Location $repo
    try {
        $branch = (git rev-parse --abbrev-ref HEAD).Trim()
        $dirty  = git status --porcelain
        git fetch --quiet origin 2>$null
        $behind = git rev-list --count HEAD..origin/main 2>$null
        $commit = (git rev-parse --short HEAD).Trim()
    }
    finally { Pop-Location }

    if ($branch -ne 'main') { throw "Tu es sur la branche '$branch'. On ne publie que depuis main (la version validee)." }
    if ($dirty -and -not $AllowDirty) { throw 'Modifications locales non commitees. Passe par une pull request, ou ajoute -AllowDirty pour un test.' }
    if ($behind -and ([int]$behind -gt 0)) { throw "Ton clone a $behind commit(s) de retard sur GitHub : fais 'git pull' d'abord." }
}
else {
    Write-Warning 'git introuvable : controle de branche ignore (acceptable pour un test).'
}

# ---------------------------------------------------------------------------------------------
# 2. Lecture de la fiche et verification de l'installeur
# ---------------------------------------------------------------------------------------------
$manifest  = Get-Content -Path (Join-Path $appDir 'app.json') -Raw | ConvertFrom-Json
$version   = $manifest.version
$file      = $manifest.installer.file
$installer = Join-Path (Join-Path (Join-Path $InstallerRoot $App) $version) $file

if (-not (Test-Path $installer)) {
    throw "Installeur introuvable : $installer. Depose-le d'abord sur le partage, dans $App\$version\."
}

$hash = (Get-FileHash -Path $installer -Algorithm SHA256).Hash
$expectedHash = "$($manifest.installer.sha256)"
if ($expectedHash -match '^[0-9A-Fa-f]{64}$') {
    if ($hash -ne $expectedHash.ToUpperInvariant()) {
        throw "Ce n'est pas le bon installeur : empreinte de la fiche = $expectedHash, empreinte du fichier = $hash"
    }
    Write-Host 'Empreinte de l''installeur conforme a la fiche.' -ForegroundColor Green
}
else {
    Write-Warning "Pas d'empreinte dans la fiche. A copier dans app.json -> installer.sha256 (via une PR) : $hash"
}

# ---------------------------------------------------------------------------------------------
# 3. Assemblage du dossier de package
# ---------------------------------------------------------------------------------------------
$out = Join-Path (Join-Path $OutputRoot $App) $version
if (Test-Path $out) { throw "Le dossier $out existe deja : cette version a deja ete publiee." }
New-Item -ItemType Directory -Path $out -Force | Out-Null

Copy-Item -Path (Join-Path $appDir 'install.ps1'), (Join-Path $appDir 'uninstall.ps1') -Destination $out
Copy-Item -Path $installer -Destination $out

[pscustomobject]@{
    app             = $manifest.name
    version         = $version
    commit          = $commit
    publishedBy     = $env:USERNAME
    publishedAt     = (Get-Date).ToString('s')
    installerSha256 = $hash
} | ConvertTo-Json | Set-Content -Path (Join-Path $out 'PUBLISHED.json') -Encoding UTF8

# ---------------------------------------------------------------------------------------------
# 4. Creation du .intunewin
# ---------------------------------------------------------------------------------------------
$intuneOut = Split-Path $out -Parent
if ($IntuneWinAppUtil) {
    & $IntuneWinAppUtil -c $out -s 'install.ps1' -o $intuneOut -q
    Write-Host "Package .intunewin cree dans $intuneOut" -ForegroundColor Green
}
else {
    Write-Host "Etape suivante : IntuneWinAppUtil.exe -c `"$out`" -s install.ps1 -o `"$intuneOut`""
}

Write-Host ''
Write-Host "Version publiee   : $($manifest.name) $version (commit $commit)"
Write-Host "Script de detection a coller dans Intune : $(Join-Path $appDir 'detect.ps1')"
Write-Host "Pense a noter le commit $commit dans la description de l'app Intune et dans le ticket."
