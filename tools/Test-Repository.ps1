<#
.SYNOPSIS
    Controles automatiques du depot, lances par GitHub Actions a chaque pull request.

.DESCRIPTION
    LIT    : les fichiers du depot.
    ECRIT  : rien. Affiche les erreurs et sort en code 1 si une erreur bloquante est trouvee.

    Controles :
      1. Fichiers interdits (installeurs, packages, cles) et fichiers de plus de 1 Mo.
      2. Structure : chaque apps/<appli> a app.json + install.ps1 + uninstall.ps1 + detect.ps1,
         chaque intune/remediations/<nom> a detect.ps1 + remediate.ps1.
      3. Coherence fiche / scripts : install.ps1 lance bien l'installeur de la fiche,
         detect.ps1 cherche bien la version de la fiche.
      4. Motifs de secrets (mot de passe en clair, cle privee, jeton...).

    Lancement local : pwsh ./tools/Test-Repository.ps1   (ou powershell.exe -File .\tools\Test-Repository.ps1)
#>
$ErrorActionPreference = 'Stop'

$root     = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$errors   = New-Object System.Collections.Generic.List[string]
$warnings = New-Object System.Collections.Generic.List[string]

function Get-RelativePath([string] $FullName) {
    return $FullName.Substring($root.Length).TrimStart('\', '/').Replace('\', '/')
}

$allFiles = Get-ChildItem -Path $root -Recurse -File -Force |
    Where-Object { $_.FullName -notmatch '[\\/]\.git[\\/]' -and $_.FullName -notmatch '[\\/]_publish[\\/]' }

# ---------------------------------------------------------------------------------------------
# 1. Fichiers interdits et taille
# ---------------------------------------------------------------------------------------------
$forbidden = @('.exe', '.msi', '.msp', '.mst', '.msix', '.appx', '.intunewin', '.zip', '.7z',
               '.cab', '.iso', '.wim', '.dll', '.key', '.pfx', '.pem')
foreach ($file in $allFiles) {
    $rel = Get-RelativePath $file.FullName
    if ($forbidden -contains $file.Extension.ToLowerInvariant()) {
        $errors.Add("Fichier interdit dans Git : $rel (installeurs, packages et cles restent hors du depot)")
    }
    elseif ($file.Length -gt 1MB) {
        $errors.Add("Fichier trop gros (plus de 1 Mo) : $rel")
    }
}

# ---------------------------------------------------------------------------------------------
# 2 et 3. Structure des applis et coherence fiche / scripts
# ---------------------------------------------------------------------------------------------
$appsDir = Join-Path $root 'apps'
if (Test-Path $appsDir) {
    foreach ($app in Get-ChildItem -Path $appsDir -Directory) {
        $name = $app.Name
        foreach ($required in 'app.json', 'install.ps1', 'uninstall.ps1', 'detect.ps1') {
            if (-not (Test-Path (Join-Path $app.FullName $required))) {
                $errors.Add("apps/$name : fichier manquant $required")
            }
        }

        $jsonPath = Join-Path $app.FullName 'app.json'
        if (-not (Test-Path $jsonPath)) { continue }

        try {
            $manifest = Get-Content -Path $jsonPath -Raw | ConvertFrom-Json
        }
        catch {
            $errors.Add("apps/$name/app.json : JSON invalide ($($_.Exception.Message))")
            continue
        }

        foreach ($field in 'name', 'version', 'installer') {
            if (-not $manifest.$field) { $errors.Add("apps/$name/app.json : champ '$field' manquant") }
        }
        $installerFile = $null
        if ($manifest.installer) { $installerFile = $manifest.installer.file }
        if (-not $installerFile) { $errors.Add("apps/$name/app.json : champ 'installer.file' manquant") }

        # install.ps1 doit lancer l'installeur indique dans la fiche
        $installPath = Join-Path $app.FullName 'install.ps1'
        if ($installerFile -and (Test-Path $installPath)) {
            if (-not (Select-String -Path $installPath -SimpleMatch $installerFile -Quiet)) {
                $errors.Add("apps/$name : install.ps1 ne lance pas l'installeur de la fiche ($installerFile)")
            }
        }

        # detect.ps1 doit chercher la version indiquee dans la fiche
        $detectPath = Join-Path $app.FullName 'detect.ps1'
        if ($manifest.version -and (Test-Path $detectPath)) {
            if (-not (Select-String -Path $detectPath -SimpleMatch "'$($manifest.version)'" -Quiet)) {
                $errors.Add("apps/$name : detect.ps1 ne cherche pas la version de la fiche ($($manifest.version))")
            }
            $detectText = Get-Content -Path $detectPath -Raw
            if ($detectText -notmatch 'Write-Output') {
                $warnings.Add("apps/$name/detect.ps1 : pas de Write-Output (Intune attend un texte sur STDOUT quand l'appli est detectee)")
            }
        }
    }
}

$remediationsDir = Join-Path $root 'intune/remediations'
if (Test-Path $remediationsDir) {
    foreach ($remediation in Get-ChildItem -Path $remediationsDir -Directory) {
        foreach ($required in 'detect.ps1', 'remediate.ps1') {
            if (-not (Test-Path (Join-Path $remediation.FullName $required))) {
                $errors.Add("intune/remediations/$($remediation.Name) : fichier manquant $required")
            }
        }
    }
}

# ---------------------------------------------------------------------------------------------
# 4. Motifs de secrets (on n'affiche jamais la valeur trouvee)
# ---------------------------------------------------------------------------------------------
$secretPatterns = [ordered]@{
    'ConvertTo-SecureString -AsPlainText' = '(?i)ConvertTo-SecureString\b.*-AsPlainText'
    'net use /user:'                      = '(?i)\bnet\s+use\b.*/user:'
    'Mot de passe litteral'               = '(?i)\b(password|passwd|pwd|pass|motdepasse|mot_de_passe)\b\s*[:=]\s*["''][^"''$\s]{4,}["'']'
    'Parametre -Password litteral'        = '(?i)-(password|pwd|pass)\s+["''][^"''$]{4,}["'']'
    'Secret ou cle API'                   = '(?i)\b(client_?secret|api[_-]?key|access[_-]?key|token|bearer)\b\s*[:=]\s*["''][A-Za-z0-9_\-\./\+=]{16,}["'']'
    'Jeton GitHub'                        = '\bgh[pousr]_[A-Za-z0-9]{36}\b'
    'Cle privee'                          = '-----BEGIN (RSA |EC |OPENSSH |DSA )?PRIVATE KEY-----'
}
$textExtensions = @('.ps1', '.psm1', '.psd1', '.cmd', '.bat', '.vbs', '.json', '.xml', '.txt', '.ini', '.reg', '.ovpn', '.yml', '.yaml')

foreach ($file in $allFiles) {
    if ($textExtensions -notcontains $file.Extension.ToLowerInvariant()) { continue }
    if ($file.FullName -eq $PSCommandPath) { continue }   # ce script contient les motifs eux-memes
    $lineNumber = 0
    foreach ($line in [System.IO.File]::ReadAllLines($file.FullName)) {
        $lineNumber++
        foreach ($patternName in $secretPatterns.Keys) {
            if ($line -cmatch $secretPatterns[$patternName]) {
                $errors.Add("Secret possible ($patternName) : $(Get-RelativePath $file.FullName) ligne $lineNumber")
            }
        }
    }
}

# ---------------------------------------------------------------------------------------------
# Resultat
# ---------------------------------------------------------------------------------------------
foreach ($warning in $warnings) { Write-Host "AVERTISSEMENT : $warning" -ForegroundColor Yellow }
foreach ($err in $errors)       { Write-Host "ERREUR : $err" -ForegroundColor Red }

if ($errors.Count -gt 0) {
    Write-Host "`n$($errors.Count) erreur(s) : la pull request est bloquee." -ForegroundColor Red
    exit 1
}
Write-Host "`nTous les controles sont OK ($($allFiles.Count) fichiers verifies)." -ForegroundColor Green
exit 0
