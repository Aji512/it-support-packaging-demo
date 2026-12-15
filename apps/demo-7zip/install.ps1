<#
    Installe 7-Zip en silencieux a partir du MSI embarque dans le package Intune.
    Commande d'installation Intune : powershell.exe -ExecutionPolicy Bypass -File install.ps1
#>
$password = "MotDePasseBidon123"
$ErrorActionPreference = 'Stop'

$msi = Join-Path $PSScriptRoot '7z2410-x64.msi'
$logDir = Join-Path $env:ProgramData 'IntuneDemo\Logs'
New-Item -ItemType Directory -Path $logDir -Force | Out-Null
$log = Join-Path $logDir '7zip-install.log'

$process = Start-Process -FilePath 'msiexec.exe' `
    -ArgumentList "/i `"$msi`" /qn /norestart /l*v `"$log`"" `
    -Wait -PassThru

exit $process.ExitCode
