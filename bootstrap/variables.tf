variable "cluster_resource_group_name" {
  description = "Grupo de recursos donde GitHub Actions crea el clúster"
  type        = string
  default     = "rg-aks-multizone"
}

variable "github_subject_prefix" {
  description = "Repositorio de GitHub autorizado, con los ID de la cuenta y del repositorio"
  type        = string
}

variable "location" {
  description = "Región de Azure"
  type        = string
  default     = "chilecentral"
}

variable "shared_resource_group_name" {
  description = "Grupo de recursos para la identidad y el almacenamiento del estado"
  type        = string
  default     = "rg-aks-multizone-shared"
}

variable "storage_account_name" {
  description = "Cuenta de almacenamiento del estado. El nombre debe ser único en todo Azure"
  type        = string
  default     = "staksmultizonetf01"
}

variable "subscription_id" {
  description = "ID de la suscripción de Azure"
  type        = string
}
