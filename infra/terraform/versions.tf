terraform {
  required_version = ">= 1.6.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.10"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }

  # Para entornos compartidos/productivos, habilitar remote state en Azure Storage Account:
  # backend "azurerm" {
  #   resource_group_name  = "rg-tfstate-devops"
  #   storage_account_name = "sttfstatedevops"
  #   container_name       = "tfstate"
  #   key                  = "devsu-demo/prod.terraform.tfstate"
  # }
}

provider "azurerm" {
  features {
    key_vault {
      purge_soft_delete_on_destroy    = false
      recover_soft_deleted_key_vaults = true
    }
  }
}
