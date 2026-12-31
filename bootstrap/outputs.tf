# Valores que se guardan como secrets en GitHub.

output "azure_client_id" {
  description = "Valor del secret AZURE_CLIENT_ID"
  value       = azurerm_user_assigned_identity.github.client_id
}

output "azure_tenant_id" {
  description = "Valor del secret AZURE_TENANT_ID"
  value       = data.azurerm_client_config.current.tenant_id
}
