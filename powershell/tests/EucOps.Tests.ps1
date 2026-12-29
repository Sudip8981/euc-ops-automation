BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\EucOps\EucOps.psd1') -Force
}

Describe 'Get-StaleDevice' {
    It 'returns only devices that have not synced within the window' {
        $now = [datetime]'2026-01-10'
        $devices = @(
            [pscustomobject]@{ deviceName = 'A'; lastSyncDateTime = '2026-01-09T00:00:00Z' },
            [pscustomobject]@{ deviceName = 'B'; lastSyncDateTime = '2025-12-01T00:00:00Z' }
        )
        $result = Get-StaleDevice -Device $devices -Now $now
        $result.deviceName | Should -Be 'B'
    }
}

Describe 'Test-DeviceCompliance' {
    It 'flags an unencrypted device' {
        $d = [pscustomobject]@{ deviceName = 'A'; complianceState = 'compliant'; isEncrypted = $false }
        (Test-DeviceCompliance -Device $d).Issues | Should -Contain 'bitlocker_off'
    }
    It 'passes a healthy device' {
        $d = [pscustomobject]@{ deviceName = 'A'; complianceState = 'compliant'; isEncrypted = $true }
        (Test-DeviceCompliance -Device $d).Compliant | Should -BeTrue
    }
}

Describe 'Invoke-WithRetry' {
    It 'retries and then succeeds' {
        $script:count = 0
        $r = Invoke-WithRetry -DelaySeconds 0 -ScriptBlock {
            $script:count++
            if ($script:count -lt 3) { throw 'fail' }
            'ok'
        }
        $r | Should -Be 'ok'
    }
    It 'throws after max attempts' {
        { Invoke-WithRetry -MaxAttempts 2 -DelaySeconds 0 -ScriptBlock { throw 'x' } } | Should -Throw
    }
}
