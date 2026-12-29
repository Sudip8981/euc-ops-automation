# Grants the Function's managed identity READ access to Intune devices via Microsoft Graph.
# Run once in PowerShell as a Global Admin / Privileged Role Admin.
param([Parameter(Mandatory)][string]$FunctionPrincipalId)

Install-Module Microsoft.Graph.Applications -Scope CurrentUser -Force
Connect-MgGraph -Scopes 'AppRoleAssignment.ReadWrite.All', 'Application.Read.All'

$graphSp = Get-MgServicePrincipal -Filter "appId eq '00000003-0000-0000-c000-000000000000'"
$role = $graphSp.AppRoles | Where-Object { $_.Value -eq 'DeviceManagementManagedDevices.Read.All' }

New-MgServicePrincipalAppRoleAssignment -ServicePrincipalId $FunctionPrincipalId `
    -PrincipalId $FunctionPrincipalId -ResourceId $graphSp.Id -AppRoleId $role.Id
Write-Host 'Granted DeviceManagementManagedDevices.Read.All'
