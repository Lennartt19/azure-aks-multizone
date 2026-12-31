# El provider es el plugin que permite a Terraform hablar con Azure.
# Usa la sesión iniciada con "az login".
provider "azurerm" {
  # Este bloque es obligatorio, aunque esté vacío.
  features {}

  # Suscripción donde se crea todo (su valor está en terraform.tfvars).
  subscription_id = var.subscription_id

  # No registra servicios de Azure automáticamente: deben estar
  # registrados antes en la suscripción.
  resource_provider_registrations = "none"

  # Accede al almacenamiento con tu identidad, no con claves.
  storage_use_azuread = true
}
