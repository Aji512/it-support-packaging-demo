<#
    Remediation Intune (exemple generique) - correction : desactive mDNS.
#>
$ErrorActionPreference = 'Stop'
$path = 'HKLM:\SYSTEM\CurrentControlSet\Services\Dnscache\Parameters'

try {
    New-ItemProperty -Path $path -Name 'EnableMDNS' -Value 0 -PropertyType DWord -Force | Out-Null
    Write-Output 'mDNS desactive'
    exit 0
}
catch {
    Write-Output "Echec : $($_.Exception.Message)"
    exit 1
}
