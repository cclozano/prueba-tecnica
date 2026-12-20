# Devsu DevOps - Prueba Tecnica (Java / Spring Boot)

Autor: Carlos Lozano Vergara
Stack: Java 17, Spring Boot 4, Maven, Docker, Kubernetes (Helm v3), GitHub Actions, Terraform (Azure AKS)

Resolucion de la prueba tecnica DevOps usando como base `demo-devops-java`, preparada para despliegue productivo en Kubernetes con controles de seguridad en el pipeline (Shift-Left) e Infraestructura como Codigo en Azure.

## 1. Aplicacion base y cambios realizados

De las tres opciones (Java, Node.js y Python) elegi `demo-devops-java` porque es el ecosistema con el que trabajo a diario en microservicios productivos.

Mantuve sin cambios el modelo de dominio y el contrato REST (`/api/users`), aplicando ajustes puntuales para que el servicio corra de forma segura en contenedores y con varias replicas en Kubernetes:

| Area | Cambio | Motivo |
| :--- | :--- | :--- |
| Seguridad y dependencias | Actualizacion a Spring Boot 4.0.11, `springdoc-openapi 3.3.0` y `postgresql 42.7.15` (target Java 17). | La version base (`3.0.5`) traia CVEs `CRITICAL/HIGH` en Tomcat, Spring, Jackson y H2. Con la actualizacion Trivy reporta 0 CVEs `CRITICAL/HIGH`. |
| Persistencia multi-replica | Soporte para PostgreSQL en perfil `prod` (`application-prod.properties`) con HikariCP y seed idempotente (`data-postgres.sql` con `ON CONFLICT DO NOTHING`), manteniendo H2 para local y tests (`data-h2.sql` con `MERGE INTO`). | Con 2 o mas replicas en K8s, H2 en archivo local genera bloqueos e inconsistencia entre pods; ademas un `INSERT` plano fallaria al levantar la segunda replica. |
| Probes y observabilidad | `spring-boot-starter-actuator` y `micrometer-registry-prometheus` (`/api/actuator/health/liveness`, `/readiness`, `/prometheus`), `server.shutdown=graceful` (30s) y compresion HTTP. | Healthchecks reales en Docker/K8s, rolling updates sin cortes y metricas para Prometheus. |
| Calidad y tests | Inyeccion por constructor en `UserMapper`, manejo seguro de `null` en `RestResponseEntityExceptionHandler`, limpieza de `${PORT:8000}` y 17 pruebas JUnit 5 / MockMvc (CRUD, 404, 400 duplicado, validaciones y probes). | Cobertura con JaCoCo (88.1% sobre el bundle verificado, gate >= 75%) y analisis estatico con Checkstyle y SpotBugs/FindSecBugs (0 violaciones, 0 bugs). |

## 2. Arquitectura y diagramas

### Despliegue en Kubernetes (Produccion / Local)

```mermaid
flowchart LR
    Client["Cliente / API Consumer"] -->|HTTPS / TLS| DNS["DNS + cert-manager\n(Let's Encrypt)"]
    DNS --> Ingress["Ingress Controller (NGINX)\nPath: /api | Rate Limit"]

    subgraph K8S["Kubernetes Cluster (AKS / Local)"]
        Ingress --> SVC["Service ClusterIP :80 -> :8000"]

        subgraph NS["Namespace: devsu-demo"]
            SVC --> Pod1["Pod 1: devsu-demo-java\nNon-root 1001, RO rootfs\nLiveness/Readiness Probes"]
            SVC --> Pod2["Pod 2..N: devsu-demo-java\nNon-root 1001, RO rootfs\nLiveness/Readiness Probes"]

            HPA["HPA (autoscaling/v2)\nmin: 2, max: 6\nCPU 70% / Mem 80%"] -.->|Escala| Pod1
            HPA -.->|Escala| Pod2
            PDB["PodDisruptionBudget\nminAvailable: 1"] -.-> Pod1
            NETPOL["NetworkPolicy\nIngress: NGINX + Monitoring\nEgress: DNS :53 + DB :5432"] -.-> Pod1

            CM["ConfigMap\n(PORT, perfiles, JAVA_OPTS)"] --> Pod1
            CM --> Pod2
            SEC["Secret / Key Vault CSI\n(USERNAME_DB, PASSWORD_DB)"] --> Pod1
            SEC --> Pod2
        end

        Pod1 -->|:5432| DB["PostgreSQL 16\n(StatefulSet en local/CI\no Azure PostgreSQL en Prod)"]
        Pod2 -->|:5432| DB
        PROM["Prometheus / Azure Monitor\nScrape /api/actuator/prometheus"] -.-> Pod1
    end

    KV["Azure Key Vault\n(RBAC + Workload Identity)"] -.->|CSI Sync en Prod| SEC
```

### Flujo del Pipeline CI/CD (GitHub Actions)

```mermaid
flowchart LR
    A["Push / PR\n(main, develop)"] --> B["1. Build & Quality\nMaven compile, 17 Tests\nJaCoCo >=75%, Checkstyle\nSpotBugs + FindSecBugs\nSonarCloud (opcional)"]
    A --> C["2. Security & IaC\nTrivy FS (SCA + Secrets)\nTrivy Config (Docker/Helm/TF)\nHelm Lint, Terraform Validate"]
    B --> D["3. Container Build & Scan\nDocker Buildx Multi-stage\nTrivy Image Scan\n(Gate: 0 CRITICAL/HIGH)"]
    C --> D
    D -->|main / develop| E["Push GHCR\nTag inmutable sha-xxxxxxx\n+ latest en main"]
    E -->|main / manual| F["4. Deploy Kubernetes\nHelm upgrade --install --atomic\nAKS/EKS (si KUBE_CONFIG_DATA)\no Kind efimero en CI"]
    F --> G["Rollout Check &\nSmoke Tests HTTP\n(/actuator/health + CRUD /users)"]
```

## 3. Estructura del proyecto

```text
.
├── .github/workflows/ci-cd.yml    # Pipeline CI/CD en GitHub Actions
├── config/
│   ├── checkstyle/checkstyle.xml
│   └── spotbugs/exclude.xml
├── docs/evidence/
│   └── local-verification.md      # Evidencia de ejecucion local y CI/CD
├── helm/
│   ├── devsu-demo-java/           # Helm Chart v3 (values.yaml, values-local.yaml, values-prod.yaml)
│   └── extras/
│       ├── cluster-issuer.yaml
│       └── secret-provider-class.yaml
├── infra/terraform/               # IaC en Azure (VNet, AKS + Cilium + OIDC, ACR, Key Vault)
├── src/                           # Codigo Spring Boot 4 y 17 tests
├── Dockerfile
├── .dockerignore
├── docker-compose.yml
├── Makefile
└── pom.xml
```

## 4. Dockerizacion

El [`Dockerfile`](Dockerfile) usa un build multi-stage compatible con `amd64` y `arm64`:

1. Stage `builder` (`maven:3.9-eclipse-temurin-17`): copia `pom.xml` aparte para cachear dependencias (`dependency:go-offline`) antes de compilar el JAR.
2. Stage `runtime` (`eclipse-temurin:17-jre-noble`):
   - Aplica `apt-get upgrade` para dejar la imagen base sin CVEs `CRITICAL/HIGH`.
   - Crea y ejecuta bajo el usuario sin privilegios `appuser` (`1001:1001`), con permisos sobre `/app/data` para H2 en ejecucion standalone.
   - Configura `JAVA_OPTS` conscientes de cgroups (`-XX:MaxRAMPercentage=75.0 -XX:+UseG1GC`).
   - Usa `exec java ...` para que la JVM corra como PID 1 y reciba `SIGTERM` en el graceful shutdown de Kubernetes.
   - Define `HEALTHCHECK` contra `/api/actuator/health` y expone el puerto `8000` (configurable con `PORT`).

### Ejecucion local con Docker / Docker Compose

```bash
# Opcion 1: App + PostgreSQL 16 (perfil prod)
make compose-up
curl http://localhost:8000/api/actuator/health
curl http://localhost:8000/api/users
# Swagger UI: http://localhost:8000/api/swagger-ui/index.html

make compose-down

# Opcion 2: Imagen standalone (usa H2 en /app/data/test)
make docker-build
make docker-run
```

## 5. Despliegue en Kubernetes (Helm Chart v3)

Empaquete los manifiestos en un Helm Chart (`helm/devsu-demo-java`) con valores separados por ambiente (`values-local.yaml` y `values-prod.yaml`) para reutilizar la misma definicion en local, CI y produccion.

Recursos incluidos en el chart:

- `Deployment`: minimo 2 replicas (`3` en prod), `RollingUpdate` (`maxUnavailable: 0`, `maxSurge: 1`), `startupProbe`/`readinessProbe`/`livenessProbe`, `requests`/`limits`, `topologySpreadConstraints` + `podAntiAffinity`, `terminationGracePeriodSeconds: 45`, anotaciones `checksum/config` y `checksum/secret` para reciclar pods ante cambios de configuracion, y `securityContext` endurecido (`runAsNonRoot: true`, `readOnlyRootFilesystem: true`, `allowPrivilegeEscalation: false`, `capabilities.drop: [ALL]`, `seccompProfile: RuntimeDefault`).
- `HorizontalPodAutoscaler` (`autoscaling/v2`): escala de 2 a 6 replicas (3 a 10 en prod) por CPU (70%) y memoria (80%), con `stabilizationWindowSeconds: 300` en scaleDown.
- `PodDisruptionBudget` (`policy/v1`): `minAvailable: 1` (2 en prod) para mantener disponibilidad durante mantenimientos o upgrades de nodos.
- `ConfigMap` y `Secret`: separacion entre configuracion y credenciales. En `values-prod.yaml` se usa `secrets.existingSecret` para leer secretos sincronizados desde Azure Key Vault CSI sin versionar passwords en Git.
- `Service` (`ClusterIP`) e `Ingress` (`networking.k8s.io/v1`): enrutamiento de `/api` con NGINX Ingress, rate limiting, timeouts y TLS con `cert-manager`.
- `NetworkPolicy`: dos politicas separadas por etiqueta `app.kubernetes.io/component`. La de `api` permite trafico entrante solo desde el Ingress Controller, namespace `monitoring` y el mismo namespace al puerto `8000` (egress limitado a CoreDNS `53` y PostgreSQL `5432`). La de `database` restringe el puerto `5432` exclusivamente a los pods `component=api`.
- `ServiceAccount` dedicado con `automountServiceAccountToken: false`.
- `StatefulSet` de PostgreSQL (`postgresql.enabled`): activo en local/CI con `readOnlyRootFilesystem: true` y toggle de PVC/storage efimero; desactivado en `values-prod.yaml` para apuntar a una BD gestionada (Azure PostgreSQL Flexible Server / RDS).

### Despliegue en Kubernetes local (OrbStack / Minikube / Docker Desktop)

```bash
# 1. Construir imagen local
make docker-build
# En Minikube cargar antes con: minikube image load devsu-demo-java:local

# 2. Validar chart y desplegar en namespace devsu-demo
make helm-lint
make helm-deploy-local

# 3. Revisar recursos creados
kubectl get pods,svc,ingress,hpa,pdb,cm,secret,netpol -n devsu-demo

# 4. Probar endpoints (port-forward o Ingress agregando 127.0.0.1 devsu-demo.local en /etc/hosts)
kubectl port-forward svc/devsu-demo-java 8000:80 -n devsu-demo
curl http://localhost:8000/api/actuator/health
curl http://localhost:8000/api/users
```

## 6. Pipeline CI/CD (GitHub Actions)

Definido en [`.github/workflows/ci-cd.yml`](.github/workflows/ci-cd.yml). Todos los controles obligatorios corren sin depender de tokens externos para que el pipeline sea reproducible en cualquier ejecucion:

1. `build-and-quality`: compilacion Maven, 17 pruebas JUnit 5/MockMvc, cobertura JaCoCo con gate `>= 75%`, Checkstyle, SpotBugs + FindSecBugs y paso opcional de SonarCloud (se ejecuta solo si existen `SONAR_TOKEN`, `SONAR_ORG` y `SONAR_PROJECT_KEY`). Publica resumen en el Job Summary y sube los reportes como artefactos.
2. `security-and-iac-validation`: escaneo Trivy de dependencias y secretos (`fs`) y de misconfiguraciones (`config`) en Dockerfile, Helm y Terraform (bloqueante en `CRITICAL/HIGH`), seguido de `helm lint`, `helm template`, `terraform fmt -check` y `terraform validate`.
3. `docker-build-and-push`: construye la imagen con Docker Buildx, la escanea con Trivy antes de subirla (`exit-code: 1` ante `CRITICAL/HIGH` con fix) y publica en GHCR (`ghcr.io`) con tag inmutable `sha-<commit>` (y `latest` en `main`) usando `GITHUB_TOKEN`.
4. `deploy-kubernetes`:
   - Si existe el secreto `KUBE_CONFIG_DATA` (kubeconfig en base64), despliega en el cluster remoto (AKS/EKS) con `helm upgrade --install --atomic` y `values-prod.yaml`.
   - Si no esta configurado, levanta un cluster Kubernetes con Kind en el runner, carga la imagen publicada, despliega el Helm Chart completo (2 replicas + PostgreSQL + ConfigMap + Secret + HPA + PDB + Ingress + NetworkPolicy), verifica `kubectl rollout status` y corre smoke tests HTTP (health + GET/POST/GET persistido entre replicas).

Evidencia de ejecucion:

- Ejecucion publica en verde (4/4 jobs): [GitHub Actions Run #50534886340](https://github.com/cclozano/prueba-tecnica/actions/runs/50534886340)
- Resultados locales y salidas de Kubernetes: [`docs/evidence/local-verification.md`](docs/evidence/local-verification.md)

## 7. Infraestructura como Codigo - Puntos Extra (Terraform en Azure)

En [`infra/terraform/`](infra/terraform/) esta el codigo Terraform para aprovisionar el entorno en Microsoft Azure:

- Red: Virtual Network (`10.20.0.0/16`), subred dedicada para nodos AKS (`snet-aks-nodes`), subred privada para datos (`snet-data-private`) y NSG restringido a `AzureLoadBalancer`.
- AKS: cluster administrado con Azure CNI Overlay + Cilium (soporte nativo de `NetworkPolicy`), Cluster Autoscaler (2-4 nodos), RBAC, OIDC Issuer + Workload Identity, Key Vault Secrets Provider CSI con rotacion automatica, `authorized_ip_ranges` en el API Server y Container Insights (Log Analytics).
- ACR: registro privado con `admin_enabled = false` y rol `AcrPull` asignado a la Managed Identity del kubelet de AKS.
- Key Vault: autorizacion RBAC, soft delete, purge protection, ACLs de red y rol `Key Vault Secrets User` para el CSI Driver.

Comandos de ejecucion en [`infra/terraform/README.md`](infra/terraform/README.md).

## 8. Consideraciones para produccion

Adicional a lo implementado en el repositorio, para operar este servicio en un entorno corporativo contemplaria:

- DNS y TLS automatico con `external-dns` sobre Azure DNS / Route53 (anotacion `external-dns.alpha.kubernetes.io/hostname` ya incluida en [`values-prod.yaml`](helm/devsu-demo-java/values-prod.yaml)) y `cert-manager` con Let's Encrypt ([`helm/extras/cluster-issuer.yaml`](helm/extras/cluster-issuer.yaml)).
- Secretos sincronizados desde Azure Key Vault con el Secrets Store CSI Driver (habilitado en `aks.tf`) mediante [`helm/extras/secret-provider-class.yaml`](helm/extras/secret-provider-class.yaml), evitando credenciales estaticas en Git o en el pipeline.
- Evolucion a GitOps con ArgoCD, separando el repo de manifiestos para que el pipeline solo actualice el tag inmutable en `values.yaml` sin requerir `kubeconfig` en GitHub Actions.
- Monitoreo de `/api/actuator/prometheus` con Prometheus/Grafana o Azure Monitor, trazas con OpenTelemetry y seguimiento de `container_cpu_cfs_throttled_seconds_total` para ajustar `limits.cpu` segun trafico real.
- Reemplazar `ddl-auto=update` por migraciones versionadas con Flyway o Liquibase sobre Azure Database for PostgreSQL Flexible Server con HA y backups automaticos.

## 9. Alcance y aclaraciones

- Endpoint publico y `terraform apply`: para evitar mantener costos fijos de un cluster AKS levantado en una suscripcion personal, el despliegue en Kubernetes se valida de extremo a extremo de forma local con Helm y en GitHub Actions mediante un cluster Kind en cada ejecucion sobre `main`. El codigo Terraform esta validado con `terraform fmt`, `terraform validate` y `trivy config` (0 hallazgos `CRITICAL/HIGH`), listo para ejecutar `terraform apply` y conectar el pipeline al cluster mediante `KUBE_CONFIG_DATA`.
- SonarCloud: quedo como paso condicional en GitHub Actions (`SONAR_TOKEN`) para no romper ejecuciones sin cuenta externa; el analisis estatico obligatorio corre siempre con Checkstyle + SpotBugs/FindSecBugs y la seguridad con Trivy.

## 10. Desarrollo local con Maven

```bash
# Compilar, correr 17 tests, verificar cobertura JaCoCo >=75% y analisis estatico
make verify

# Ejecutar la aplicacion en local (puerto 8000, H2 en ./data/test)
mvn spring-boot:run
```
