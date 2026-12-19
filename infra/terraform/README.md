# Infraestructura como Código (Terraform — Microsoft Azure)

Módulo Terraform para aprovisionar la infraestructura base productiva en Azure:
- **Resource Group** y **Log Analytics Workspace** (Container Insights)
- **Virtual Network** con subredes segmentadas (nodos AKS y capa de datos privada) + **NSG**
- **Azure Kubernetes Service (AKS)** con RBAC, **Azure CNI Overlay + Cilium** (soporte nativo de `NetworkPolicy`), **Cluster Autoscaler** (2–4 nodos), **OIDC / Workload Identity** y **Key Vault Secrets Provider CSI**
- **Azure Container Registry (ACR)** sin cuenta admin y rol `AcrPull` asignado a la identidad gestionada de AKS
- **Azure Key Vault** con autorización RBAC y ACLs de red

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

Para guardar evidencia de ejecución (`apply` y `output`) dentro del repositorio:

```bash
terraform apply -auto-approve | tee ../../docs/evidence/terraform-apply.log
terraform output | tee ../../docs/evidence/terraform-output.log
```

## Limpieza de recursos

```bash
terraform destroy
```
