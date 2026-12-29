# Intune Proactive Remediation - REMEDIATION (self-healing).
$ErrorActionPreference = 'Stop'
Set-Service -Name wuauserv -StartupType Manual
Start-Service -Name wuauserv
Write-Output 'Windows Update service re-enabled'
