@{
    RootModule        = 'EucOps.psm1'
    ModuleVersion     = '1.0.0'
    GUID              = '6f0f3c43-2b5a-4a5e-9d0e-2f6a1c0b7e11'
    Author            = 'Your Name'
    Description       = 'EUC automation helpers: audit logging, retry, drift checks.'
    FunctionsToExport = @('Write-AuditLog', 'Invoke-WithRetry', 'Get-StaleDevice', 'Test-DeviceCompliance')
}
