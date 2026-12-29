function Write-AuditLog {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Message, [string]$Level = 'INFO')
    $line = '{0} [{1}] {2}' -f (Get-Date -Format o), $Level, $Message
    Write-Verbose $line
    $line
}

function Invoke-WithRetry {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][scriptblock]$ScriptBlock,
        [int]$MaxAttempts = 3,
        [int]$DelaySeconds = 1
    )
    for ($i = 1; $i -le $MaxAttempts; $i++) {
        try { return & $ScriptBlock }
        catch {
            if ($i -eq $MaxAttempts) { throw }
            Start-Sleep -Seconds ($DelaySeconds * $i)
        }
    }
}

function Get-StaleDevice {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][object[]]$Device,
        [int]$StaleDays = 7,
        [datetime]$Now = (Get-Date)
    )
    $Device | Where-Object {
        -not $_.lastSyncDateTime -or ([datetime]$_.lastSyncDateTime) -lt $Now.AddDays(-$StaleDays)
    }
}

function Test-DeviceCompliance {
    [CmdletBinding()]
    param([Parameter(Mandatory)][object]$Device)
    $issues = @()
    if ($Device.complianceState -ne 'compliant') { $issues += 'noncompliant' }
    if ($Device.isEncrypted -eq $false) { $issues += 'bitlocker_off' }
    [pscustomobject]@{ DeviceName = $Device.deviceName; Compliant = ($issues.Count -eq 0); Issues = $issues }
}

Export-ModuleMember -Function Write-AuditLog, Invoke-WithRetry, Get-StaleDevice, Test-DeviceCompliance
