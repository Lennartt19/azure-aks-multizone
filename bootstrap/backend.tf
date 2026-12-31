# Estado de esta carpeta. Se guarda en el almacenamiento que ella misma crea,
# en un contenedor al que GitHub Actions no tiene acceso.
# La primera vez aún no existe: el README explica cómo hacerlo.
terraform {
  backend "azurerm" {
    resource_group_name  = "rg-aks-multizone-shared"
    storage_account_name = "staksmultizonetf01"
    container_name       = "bootstrap"
    key                  = "bootstrap.tfstate"
    use_azuread_auth     = true
  }
}
