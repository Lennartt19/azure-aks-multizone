# Un bloque "resource" describe algo que Terraform va a crear.
# Formato: resource "<tipo>" "<nombre interno>" { ... }

# 1. Grupo de recursos: la carpeta de Azure que contiene el clúster.
# Un bloque "data" consulta algo que ya existe. El grupo lo crea bootstrap/.
data "azurerm_resource_group" "kubernetes" {
  name = var.resource_group_name
}

# 2. Clúster de Kubernetes administrado por Azure (AKS).
resource "azurerm_kubernetes_cluster" "primary" {
  name = var.cluster_name

  # Se toman del grupo de recursos de arriba.
  location            = data.azurerm_resource_group.kubernetes.location
  resource_group_name = data.azurerm_resource_group.kubernetes.name

  dns_prefix         = var.cluster_name # Inicio de la dirección del API server
  kubernetes_version = var.kubernetes_version
  sku_tier           = "Free" # Control plane sin costo y sin SLA

  # Sin actualizaciones automáticas de los nodos: necesitan un nodo temporal
  # extra y la cuota de 6 vCPU ya está completa.
  node_os_upgrade_channel = "None"

  # Los nodos: las VM donde se ejecutan los pods.
  default_node_pool {
    name            = "system"
    node_count      = var.node_count
    vm_size         = var.vm_size
    zones           = var.zones # Con 3 nodos y 3 zonas, Azure pone uno en cada una
    os_disk_size_gb = 32        # Sin esto, AKS suele usar 128 GB, que cuesta más
  }

  # Obligatorio desde la versión 5 del provider.
  # "Manual" = la cantidad de nodos se define aquí; Azure no crea nodos por su cuenta.
  node_provisioning_profile {
    mode = "Manual"
  }

  # Identidad con la que el clúster gestiona sus recursos en Azure
  # (discos, balanceador...). Azure la administra: no hay contraseñas.
  identity {
    type = "SystemAssigned"
  }

  # Red del clúster.
  network_profile {
    network_plugin      = "azure"
    network_plugin_mode = "overlay"  # Los pods usan una red interna propia
    load_balancer_sku   = "standard" # Necesario para usar zonas de disponibilidad
  }
}
