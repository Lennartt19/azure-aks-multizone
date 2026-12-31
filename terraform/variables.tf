# Las variables son los valores que se pueden cambiar sin tocar main.tf.
# Se usan escribiendo var.<nombre>.

variable "cluster_name" {
  description = "Nombre del clúster de Kubernetes"
  type        = string
  default     = "aks-multizone"
}

variable "kubernetes_version" {
  description = "Versión de Kubernetes"
  type        = string
  default     = "1.36"
}

variable "node_count" {
  description = "Cantidad de nodos"
  type        = number
  default     = 3 # 3 nodos x 2 vCPU = 6 vCPU, la cuota disponible por región
}

variable "resource_group_name" {
  description = "Nombre del grupo de recursos"
  type        = string
  default     = "rg-aks-multizone"
}

# No tiene "default", así que es obligatoria. Su valor está en terraform.tfvars.
variable "subscription_id" {
  description = "ID de la suscripción de Azure"
  type        = string
}

variable "vm_size" {
  description = "Tamaño de cada nodo"
  type        = string
  default     = "Standard_B2as_v2" # 2 vCPU y 8 GB de RAM
}

variable "zones" {
  description = "Zonas de disponibilidad donde se reparten los nodos"
  type        = list(string)
  default     = ["1", "2", "3"]
}
