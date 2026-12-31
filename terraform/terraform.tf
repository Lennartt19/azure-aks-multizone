# Versiones de Terraform y del provider que usa este proyecto.
terraform {
  required_version = ">= 1.17.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.16" # Acepta 5.16 o superior, pero nunca la 6.0
    }
  }
}
