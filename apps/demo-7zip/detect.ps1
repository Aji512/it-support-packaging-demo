<#
    Regle de detection Intune (a coller dans l'app Intune, pas dans le package).
    Intune considere l'appli installee si le script sort en code 0 ET ecrit un texte sur STDOUT.
#>
$expected = [version]'24.09'

$keys = @(
    'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
    'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
)
$app = Get-ItemProperty -Path $keys -ErrorAction SilentlyContinue |
    Where-Object { $_.DisplayName -like '7-Zip*' } |
    Select-Object -First 1

if ($app -and $app.DisplayVersion -and ([version]$app.DisplayVersion -ge $expected)) {
    Write-Output "7-Zip $($app.DisplayVersion) detecte"
    exit 0
}
exit 1
