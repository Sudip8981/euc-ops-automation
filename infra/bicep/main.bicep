targetScope = 'resourceGroup'

@description('Short unique prefix, 3-8 lowercase letters/digits')
@minLength(3)
@maxLength(8)
param prefix string
param location string = resourceGroup().location
@description('ServiceNow instance name (e.g. dev123456). Leave empty to use the demo webhook instead.')
param servicenowInstance string = ''
param servicenowUser string = 'admin'
@secure()
param servicenowPassword string = ''
@description('Used only when servicenowInstance is empty, e.g. a https://webhook.site URL')
param demoWebhookUrl string = 'https://example.invalid/'
@secure()
param llmApiKey string = ''

var useServiceNow = !empty(servicenowInstance)
var incidentBody = {
  short_description: '@triggerBody()?[\'summary\']'
  description: '@triggerBody()?[\'details\']'
  urgency: '@triggerBody()?[\'urgency\']'
}
var serviceNowCall = {
  method: 'POST'
  uri: 'https://${servicenowInstance}.service-now.com/api/now/table/incident'
  headers: { 'Content-Type': 'application/json', Accept: 'application/json' }
  authentication: {
    type: 'Basic'
    username: servicenowUser
    password: '@parameters(\'snPassword\')'
  }
  body: union(incidentBody, { caller_id: servicenowUser })
}
var demoCall = {
  method: 'POST'
  uri: empty(demoWebhookUrl) ? 'https://example.invalid/' : demoWebhookUrl
  headers: { 'Content-Type': 'application/json' }
  body: incidentBody
}

var suffix = uniqueString(resourceGroup().id)
var kvName = '${prefix}kv${take(suffix, 6)}'

resource storage 'Microsoft.Storage/storageAccounts@2023-05-01' = {
  name: '${prefix}st${take(suffix, 6)}'
  location: location
  sku: { name: 'Standard_LRS' }
  kind: 'StorageV2'
  properties: { minimumTlsVersion: 'TLS1_2', allowBlobPublicAccess: false }
}

resource logs 'Microsoft.OperationalInsights/workspaces@2023-09-01' = {
  name: '${prefix}-logs'
  location: location
  properties: { sku: { name: 'PerGB2018' }, retentionInDays: 30 }
}

resource appi 'Microsoft.Insights/components@2020-02-02' = {
  name: '${prefix}-appi'
  location: location
  kind: 'web'
  properties: { Application_Type: 'web', WorkspaceResourceId: logs.id }
}

resource kv 'Microsoft.KeyVault/vaults@2023-07-01' = {
  name: kvName
  location: location
  properties: {
    sku: { family: 'A', name: 'standard' }
    tenantId: subscription().tenantId
    enableRbacAuthorization: true
    enableSoftDelete: true
  }
}

resource snSecret 'Microsoft.KeyVault/vaults/secrets@2023-07-01' = {
  parent: kv
  name: 'servicenow-password'
  properties: { value: empty(servicenowPassword) ? 'unset' : servicenowPassword }
}

resource llmSecret 'Microsoft.KeyVault/vaults/secrets@2023-07-01' = {
  parent: kv
  name: 'llm-api-key'
  properties: { value: empty(llmApiKey) ? 'unset' : llmApiKey }
}

resource logicApp 'Microsoft.Logic/workflows@2019-05-01' = {
  name: '${prefix}-create-incident'
  location: location
  properties: {
    state: 'Enabled'
    parameters: {
      snPassword: { value: empty(servicenowPassword) ? 'unset' : servicenowPassword }
    }
    definition: {
      '$schema': 'https://schema.management.azure.com/providers/Microsoft.Logic/schemas/2016-06-01/workflowdefinition.json#'
      contentVersion: '1.0.0.0'
      parameters: {
        snPassword: { type: 'securestring' }
      }
      triggers: {
        manual: {
          type: 'Request'
          kind: 'Http'
          inputs: {
            schema: {
              type: 'object'
              properties: {
                summary: { type: 'string' }
                details: { type: 'string' }
                urgency: { type: 'string' }
              }
            }
          }
        }
      }
      actions: {
        Create_ServiceNow_Incident: {
          type: 'Http'
          runAfter: {}
          inputs: union(useServiceNow ? serviceNowCall : demoCall, {
            retryPolicy: { type: 'exponential', count: 3, interval: 'PT10S' }
          })
        }
        Respond: {
          type: 'Response'
          kind: 'Http'
          runAfter: { Create_ServiceNow_Incident: [ 'Succeeded' ] }
          inputs: {
            statusCode: 200
            body: '@body(\'Create_ServiceNow_Incident\')'
          }
        }
      }
    }
  }
}

resource logicUrlSecret 'Microsoft.KeyVault/vaults/secrets@2023-07-01' = {
  parent: kv
  name: 'logicapp-url'
  properties: { value: listCallbackUrl('${logicApp.id}/triggers/manual', '2019-05-01').value }
}

resource plan 'Microsoft.Web/serverfarms@2023-12-01' = {
  name: '${prefix}-plan'
  location: location
  sku: { name: 'FC1', tier: 'FlexConsumption' }
  kind: 'functionapp'
  properties: { reserved: true }
}

resource deployContainer 'Microsoft.Storage/storageAccounts/blobServices/containers@2023-05-01' = {
  name: '${storage.name}/default/app-package'
}

resource func 'Microsoft.Web/sites@2023-12-01' = {
  name: '${prefix}-func-${take(suffix, 6)}'
  location: location
  kind: 'functionapp,linux'
  identity: { type: 'SystemAssigned' }
  dependsOn: [ deployContainer ]
  properties: {
    serverFarmId: plan.id
    httpsOnly: true
    functionAppConfig: {
      deployment: {
        storage: {
          type: 'blobContainer'
          value: '${storage.properties.primaryEndpoints.blob}app-package'
          authentication: { type: 'SystemAssignedIdentity' }
        }
      }
      scaleAndConcurrency: { maximumInstanceCount: 40, instanceMemoryMB: 2048 }
      runtime: { name: 'python', version: '3.11' }
    }
    siteConfig: {
      minTlsVersion: '1.2'
      appSettings: [
        { name: 'AzureWebJobsStorage__accountName', value: storage.name }
        { name: 'APPLICATIONINSIGHTS_CONNECTION_STRING', value: appi.properties.ConnectionString }
        { name: 'USE_MOCK_DATA', value: 'true' }
        { name: 'TICKET_MODE', value: useServiceNow ? 'logicapp' : 'blob' }
        { name: 'LLM_PROVIDER', value: empty(llmApiKey) ? 'none' : 'github' }
        { name: 'LLM_API_KEY', value: '@Microsoft.KeyVault(SecretUri=${llmSecret.properties.secretUri})' }
        { name: 'LOGIC_APP_URL', value: '@Microsoft.KeyVault(SecretUri=${logicUrlSecret.properties.secretUri})' }
      ]
    }
  }
}

// Key Vault Secrets User
var kvSecretsUser = '4633458b-17de-408a-b874-0445c86b69e6'
resource kvAccess 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  scope: kv
  name: guid(kv.id, func.id, kvSecretsUser)
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', kvSecretsUser)
    principalId: func.identity.principalId
    principalType: 'ServicePrincipal'
  }
}

// Storage Blob Data Owner for the function identity (deployment package, host storage, incident JSON)
var blobOwner = 'b7e6dc6d-f1e8-4753-8033-0f276bb0955b'
resource storageAccess 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  scope: storage
  name: guid(storage.id, func.id, blobOwner)
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', blobOwner)
    principalId: func.identity.principalId
    principalType: 'ServicePrincipal'
  }
}

output functionAppName string = func.name
output functionPrincipalId string = func.identity.principalId
output keyVaultName string = kv.name
