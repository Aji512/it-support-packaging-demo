<#
    Remediation Intune (exemple generique) - detection.
    Sortie 1 = probleme detecte, Intune lance alors remediate.ps1. Sortie 0 = conforme.
#>
$path = 'HKLM:\SYSTEM\CurrentControlSet\Services\Dnscache\Parameters'
$value = (Get-ItemProperty -Path $path -Name 'EnableMDNS' -ErrorAction SilentlyContinue).EnableMDNS

if ($value -eq 0) {
    Write-Output 'mDNS desactive : conforme'
    exit 0
}
Write-Output 'mDNS actif : non conforme'
exit 1
