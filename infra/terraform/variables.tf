variable "project_name" {
  description = "Nombre base del proyecto para prefijos y etiquetas de recursos"
  type        = string
  default     = "devsu-demo"
}

variable "environment" {
  description = "Ambiente de despliegue (dev, staging, prod)"
  type        = string
  default     = "prod"

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "El ambiente debe ser dev, staging o prod."
  }
}

variable "location" {
  description = "Región de Azure para los recursos"
  type        = string
  default     = "eastus2"
}

variable "kubernetes_version" {
  description = "Versión de Kubernetes para el cluster AKS"
  type        = string
  default     = "1.30"
}

variable "node_vm_size" {
  description = "Tamaño de VM para el node pool por defecto de AKS"
  type        = string
  default     = "Standard_B2s"
}

variable "node_min_count" {
  description = "Número mínimo de nodos del cluster autoscaler"
  type        = number
  default     = 2
}

variable "node_max_count" {
  description = "Número máximo de nodos del cluster autoscaler"
  type        = number
  default     = 4
}

variable "acr_sku" {
  description = "SKU del Azure Container Registry (Basic, Standard, Premium)"
  type        = string
  default     = "Standard"
}

variable "vnet_address_space" {
  description = "Espacio de direcciones CIDR de la VNet"
  type        = list(string)
  default     = ["10.20.0.0/16"]
}

variable "aks_subnet_prefix" {
  description = "CIDR de la subred para nodos AKS"
  type        = string
  default     = "10.20.1.0/24"
}

variable "data_subnet_prefix" {
  description = "CIDR de la subred privada para servicios de datos / Private Endpoints"
  type        = string
  default     = "10.20.2.0/24"
}

variable "authorized_ip_ranges" {
  description = "Rangos CIDR autorizados para acceder al API Server de AKS (reemplazar en terraform.tfvars por la IP/VPN corporativa)"
  type        = list(string)
  default     = ["198.51.100.0/24"]
}
