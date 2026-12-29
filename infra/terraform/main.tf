terraform {
  required_version = ">= 1.5"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }
}

provider "azurerm" {
  features {}
  subscription_id = var.subscription_id
}

variable "subscription_id" {
  type        = string
  description = "Azure subscription ID"
}

variable "location" {
  type    = string
  default = "eastus"
}

resource "azurerm_resource_group" "shared" {
  name     = "rg-euc-shared"
  location = var.location
  tags     = { project = "euc-ops-automation" }
}

data "azurerm_client_config" "current" {}

resource "azurerm_key_vault" "shared" {
  name                      = "kv-euc-shared-${substr(md5(azurerm_resource_group.shared.id), 0, 6)}"
  location                  = azurerm_resource_group.shared.location
  resource_group_name       = azurerm_resource_group.shared.name
  tenant_id                 = data.azurerm_client_config.current.tenant_id
  sku_name                  = "standard"
  enable_rbac_authorization = true
}

output "key_vault_name" {
  value = azurerm_key_vault.shared.name
}
