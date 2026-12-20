APP_NAME := devsu-demo-java
IMAGE_TAG := local
NAMESPACE := devsu-demo
HELM_RELEASE := devsu-demo-java
HELM_CHART := ./helm/devsu-demo-java

.PHONY: help build test verify coverage analyze docker-build docker-run compose-up compose-down helm-lint helm-template helm-deploy-local helm-destroy-local tf-validate

help:
	@echo "Comandos disponibles:"
	@echo "  build              Compila el proyecto con Maven"
	@echo "  test               Ejecuta pruebas unitarias y de integracion"
	@echo "  verify             Ejecuta build, tests, JaCoCo, Checkstyle y SpotBugs"
	@echo "  coverage           Genera reporte JaCoCo (target/site/jacoco/index.html)"
	@echo "  analyze            Ejecuta Checkstyle y SpotBugs/FindSecBugs"
	@echo "  docker-build       Construye la imagen Docker multi-stage"
	@echo "  docker-run         Ejecuta el contenedor standalone con H2"
	@echo "  compose-up         Levanta app + PostgreSQL 16 con Docker Compose"
	@echo "  compose-down       Detiene y elimina contenedores y volumenes"
	@echo "  helm-lint          Valida el Helm Chart para local y prod"
	@echo "  helm-template      Renderiza manifiestos K8s desde Helm"
	@echo "  helm-deploy-local  Despliega en Kubernetes local (namespace devsu-demo)"
	@echo "  helm-destroy-local Elimina el release local"
	@echo "  tf-validate        Valida formato y sintaxis de Terraform"

build: ## Compila el proyecto con Maven
	mvn -B clean compile

test: ## Ejecuta pruebas unitarias y de integración
	mvn -B test

verify: ## Ejecuta build + tests + JaCoCo + Checkstyle + SpotBugs
	mvn -B clean verify

coverage: ## Genera reporte JaCoCo (target/site/jacoco/index.html)
	mvn -B test jacoco:report

analyze: ## Ejecuta análisis estático (Checkstyle + SpotBugs/FindSecBugs)
	mvn -B test-compile checkstyle:check spotbugs:check

docker-build: ## Construye la imagen Docker multi-stage localmente
	docker build -t $(APP_NAME):$(IMAGE_TAG) .

docker-run: ## Ejecuta el contenedor standalone (con H2 en /app/data)
	docker run --rm -p 8000:8000 --name $(APP_NAME) $(APP_NAME):$(IMAGE_TAG)

compose-up: ## Levanta la app + PostgreSQL localmente con Docker Compose
	docker compose up -d --build

compose-down: ## Detiene y limpia los contenedores de Docker Compose
	docker compose down -v

helm-lint: ## Valida el Helm Chart para local y producción
	helm lint $(HELM_CHART)
	helm lint $(HELM_CHART) -f $(HELM_CHART)/values-local.yaml
	helm lint $(HELM_CHART) -f $(HELM_CHART)/values-prod.yaml

helm-template: ## Renderiza los manifiestos de Kubernetes generados por Helm
	helm template $(HELM_RELEASE) $(HELM_CHART) -n $(NAMESPACE) -f $(HELM_CHART)/values-local.yaml

helm-deploy-local: ## Despliega la aplicación en Kubernetes local (OrbStack/Minikube/Docker Desktop)
	helm upgrade --install $(HELM_RELEASE) $(HELM_CHART) \
		--namespace $(NAMESPACE) \
		--create-namespace \
		-f $(HELM_CHART)/values-local.yaml \
		--wait --timeout 5m

helm-destroy-local: ## Elimina el release de Kubernetes local
	helm uninstall $(HELM_RELEASE) -n $(NAMESPACE) || true
	kubectl delete namespace $(NAMESPACE) --ignore-not-found

tf-validate: ## Valida formato y sintaxis de Terraform (Azure AKS + ACR)
	cd infra/terraform && terraform fmt -check -recursive && terraform init -backend=false && terraform validate
