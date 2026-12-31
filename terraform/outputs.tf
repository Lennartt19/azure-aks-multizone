# Los outputs son datos que Terraform muestra al terminar.

output "cluster_name" {
  description = "Nombre del clúster"
  value       = azurerm_kubernetes_cluster.primary.name
}

output "connect_command" {
  description = "Comando para conectar kubectl con el clúster"
  value       = "az aks get-credentials --resource-group ${data.azurerm_resource_group.kubernetes.name} --name ${azurerm_kubernetes_cluster.primary.name}"
}
