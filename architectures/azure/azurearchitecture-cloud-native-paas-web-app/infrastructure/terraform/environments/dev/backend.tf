terraform {
  backend "azurerm" {
    resource_group_name  = "rg-terraform-state"
    storage_account_name = "sttfrearchdev"
    container_name       = "tfstate"
    key                  = "dev/cloud-native-paas-web-app.tfstate"
  }
}