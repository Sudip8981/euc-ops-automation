targetScope = 'resourceGroup'

@description('Short unique prefix, 3-8 lowercase letters/digits')
@minLength(3)
@maxLength(8)
param prefix string
param location string = resourceGroup().location
param servicenowInstance string
param servicenowUser string = 'admin'
@secure()
param servicenowPassword string
@secure()
param llmApiKey string = ''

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
  properties: { value: servicenowPassword }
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
      snPassword: { value: servicenowPassword }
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
          retryPolicy: { type: 'exponential', count: 3, interval: 'PT10S' }
          inputs: {
            method: 'POST'
            uri: 'https://${servicenowInstance}.service-now.com/api/now/table/incident'
            headers: { 'Content-Type': 'application/json', Accept: 'application/json' }
            authentication: {
              type: 'Basic'
              username: servicenowUser
              password: '@parameters(\'snPassword\')'
            }
            body: {
              short_description: '@triggerBody()?[\'summary\']'
              description: '@triggerBody()?[\'details\']'
              urgency: '@triggerBody()?[\'urgency\']'
              caller_id: servicenowUser
            }
          }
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
  sku: { name: 'Y1', tier: 'Dynamic' }
  kind: 'linux'
  properties: { reserved: true }
}

resource func 'Microsoft.Web/sites@2023-12-01' = {
  name: '${prefix}-func-${take(suffix, 6)}'
  location: location
  kind: 'functionapp,linux'
  identity: { type: 'SystemAssigned' }
  properties: {
    serverFarmId: plan.id
    httpsOnly: true
    siteConfig: {
      linuxFxVersion: 'PYTHON|3.11'
      minTlsVersion: '1.2'
      appSettings: [
        { name: 'AzureWebJobsStorage', value: 'DefaultEndpointsProtocol=https;AccountName=${storage.name};AccountKey=${storage.listKeys().keys[0].value};EndpointSuffix=${environment().suffixes.storage}' }
        { name: 'FUNCTIONS_EXTENSION_VERSION', value: '~4' }
        { name: 'FUNCTIONS_WORKER_RUNTIME', value: 'python' }
        { name: 'APPLICATIONINSIGHTS_CONNECTION_STRING', value: appi.properties.ConnectionString }
        { name: 'USE_MOCK_DATA', value: 'true' }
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

output functionAppName string = func.name
output functionPrincipalId string = func.identity.principalId
output keyVaultName string = kv.name
