# Intune Proactive Remediation - DETECTION. Exit 1 = issue found, 0 = healthy.
$svc = Get-Service -Name wuauserv -ErrorAction SilentlyContinue
if ($svc -and $svc.StartType -ne 'Disabled') { Write-Output 'Windows Update service OK'; exit 0 }
Write-Output 'Windows Update service disabled or missing'
exit 1
