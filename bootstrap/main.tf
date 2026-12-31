# Preparación inicial. Se aplica una sola vez, desde el equipo local, y crea lo
# que GitHub Actions necesita para poder entrar en Azure.

# Un bloque "data" consulta algo que ya existe: aquí, la sesión de Azure actual.
data "azurerm_client_config" "current" {}

# 1. Grupo de recursos del clúster. Se crea aquí para poder dar permisos solo
#    sobre él, y no sobre toda la suscripción.
resource "azurerm_resource_group" "kubernetes" {
  name     = var.cluster_resource_group_name
  location = var.location
}

# 2. Grupo separado para la identidad y el estado. GitHub no lo administra, así
#    que el pipeline no puede modificar su propio acceso.
resource "azurerm_resource_group" "shared" {
  name     = var.shared_resource_group_name
  location = var.location
}

# 3. Almacenamiento del estado de Terraform.
resource "azurerm_storage_account" "state" {
  name                     = var.storage_account_name
  resource_group_name      = azurerm_resource_group.shared.name
  location                 = azurerm_resource_group.shared.location
  account_tier             = "Standard"
  account_replication_type = "LRS" # Tres copias en la misma región, la más barata

  min_tls_version                 = "TLS1_2"
  allow_nested_items_to_be_public = false # Ningún contenedor puede ser público
  shared_access_key_enabled       = false # Solo acceso con identidad, sin claves

  # Permite recuperar un estado anterior o borrado por error.
  blob_properties {
    versioning_enabled = true

    delete_retention_policy {
      days = 7
    }
  }
}

# Contenedor del estado de esta carpeta.
resource "azurerm_storage_container" "bootstrap" {
  name                  = "bootstrap"
  storage_account_id    = azurerm_storage_account.state.id
  container_access_type = "private"
}

# Contenedor del estado del clúster.
resource "azurerm_storage_container" "cluster" {
  name                  = "cluster"
  storage_account_id    = azurerm_storage_account.state.id
  container_access_type = "private"
}

# 4. Identidad que usa GitHub Actions.
resource "azurerm_user_assigned_identity" "github" {
  name                = "id-github-aks-multizone"
  resource_group_name = azurerm_resource_group.shared.name
  location            = azurerm_resource_group.shared.location
}

# 5. Confianza con GitHub (OIDC): solo la rama main de este repositorio puede
#    usar la identidad. No hay contraseñas.
resource "azurerm_federated_identity_credential" "github_main" {
  name                      = "github-main"
  user_assigned_identity_id = azurerm_user_assigned_identity.github.id
  issuer                    = "https://token.actions.githubusercontent.com"
  audience                  = ["api://AzureADTokenExchange"]
  subject                   = "${var.github_subject_prefix}:ref:refs/heads/main"
}

# 6. Permisos de GitHub: administrar el grupo del clúster...
resource "azurerm_role_assignment" "github_cluster" {
  scope                = azurerm_resource_group.kubernetes.id
  role_definition_name = "Contributor"
  principal_id         = azurerm_user_assigned_identity.github.principal_id
  principal_type       = "ServicePrincipal"
}

# ...y leer y escribir solo el estado del clúster.
resource "azurerm_role_assignment" "github_state" {
  scope                = azurerm_storage_container.cluster.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = azurerm_user_assigned_identity.github.principal_id
  principal_type       = "ServicePrincipal"
}

# 7. Acceso a los dos estados para quien ejecuta esta carpeta.
resource "azurerm_role_assignment" "admin_state" {
  scope                = azurerm_storage_account.state.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = data.azurerm_client_config.current.object_id
}
