output "resource_group_name" {
  description = "Nombre del Resource Group creado en Azure"
  value       = azurerm_resource_group.main.name
}

output "aks_cluster_name" {
  description = "Nombre del cluster AKS"
  value       = azurerm_kubernetes_cluster.aks.name
}

output "aks_oidc_issuer_url" {
  description = "URL del OIDC Issuer de AKS para Workload Identity"
  value       = azurerm_kubernetes_cluster.aks.oidc_issuer_url
}

output "acr_login_server" {
  description = "Login server del Azure Container Registry"
  value       = azurerm_container_registry.main.login_server
}

output "key_vault_uri" {
  description = "URI del Azure Key Vault para gestión de secretos"
  value       = azurerm_key_vault.main.vault_uri
}

output "get_credentials_command" {
  description = "Comando para configurar kubectl contra el cluster AKS aprovisionado"
  value       = "az aks get-credentials --resource-group ${azurerm_resource_group.main.name} --name ${azurerm_kubernetes_cluster.aks.name}"
}
