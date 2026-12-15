<#
    Desinstalle 7-Zip (version MSI) en retrouvant son code produit dans le registre.
    Commande de desinstallation Intune : powershell.exe -ExecutionPolicy Bypass -File uninstall.ps1
#>
$ErrorActionPreference = 'Stop'

$keys = @(
    'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
    'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
)
$app = Get-ItemProperty -Path $keys -ErrorAction SilentlyContinue |
    Where-Object { $_.DisplayName -like '7-Zip*' } |
    Select-Object -First 1

if (-not $app) { exit 0 }   # deja absent : rien a faire

if ($app.PSChildName -match '^\{[0-9A-Fa-f-]+\}$') {
    $process = Start-Process -FilePath 'msiexec.exe' `
        -ArgumentList "/x $($app.PSChildName) /qn /norestart" `
        -Wait -PassThru
    exit $process.ExitCode
}

# Installation non-MSI : non geree dans cette demo
exit 1
