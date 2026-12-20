# Infraestructura como Codigo (Terraform - Microsoft Azure)

Modulo Terraform para aprovisionar el entorno base en Azure:

- Resource Group y Log Analytics Workspace (Container Insights)
- Virtual Network con subredes para nodos AKS y capa de datos privada, mas NSG
- Azure Kubernetes Service (AKS) con RBAC, Azure CNI Overlay + Cilium (soporte nativo de `NetworkPolicy`), Cluster Autoscaler (2-4 nodos), OIDC / Workload Identity y Key Vault Secrets Provider CSI
- Azure Container Registry (ACR) sin cuenta admin y rol `AcrPull` sobre la Managed Identity de AKS
- Azure Key Vault con autorizacion RBAC y ACLs de red

## Uso

```bash
az login
cp terraform.tfvars.example terraform.tfvars

terraform init
terraform fmt -check -recursive
terraform validate
terraform plan -out=tfplan
terraform apply tfplan
terraform output
```

## Limpieza de recursos

```bash
terraform destroy
```
