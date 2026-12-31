# El backend indica dónde se guarda el estado: el archivo en el que Terraform
# anota lo que ha creado. Se guarda en Azure Blob Storage para que el equipo
# local y GitHub Actions compartan el mismo.
# Este bloque no admite variables, por eso los valores van escritos.
terraform {
  backend "azurerm" {
    resource_group_name  = "rg-aks-multizone-shared"
    storage_account_name = "staksmultizonetf01"
    container_name       = "cluster"
    key                  = "cluster.tfstate" # Nombre del archivo de estado
    use_azuread_auth     = true              # Acceso con identidad, sin claves
  }
}
