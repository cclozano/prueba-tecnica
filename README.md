# Devsu DevOps — Prueba Técnica (Java / Spring Boot)

**Autor:** Carlos Lozano Vergara
**Stack elegido:** Java 17 · Spring Boot 4 · Maven · Docker · Kubernetes (Helm v3) · GitHub Actions · Terraform (Azure AKS)

Resolución de la prueba técnica DevOps tomando como base la aplicación `demo-devops-java` y llevándola a un esquema listo para producción con prácticas DevSecOps *Shift-Left*, despliegue declarativo en Kubernetes con alta disponibilidad y autoescalado, pipeline CI/CD automatizado e Infraestructura como Código (IaC) en Azure.

---

## 1. Selección de aplicación base y mejoras realizadas

Entre las tres opciones disponibles (Java, Node.js y Python) elegí **`demo-devops-java`** por ser el ecosistema con el que trabajo a diario en plataformas empresariales y microservicios productivos.

Sobre el código base mantuve intactos el modelo de dominio y el contrato REST (`/api/users`), incorporando ajustes necesarios para operar correctamente en contenedores y Kubernetes con múltiples réplicas:

| Área                                 | Cambio aplicado                                                                                                                                                                                                                                                          | Motivo                                                                                                                                                                                                     |
| :------------------------------------ | :----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | :--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Seguridad y dependencias**    | Actualización a **Spring Boot 4.0.11**, `springdoc-openapi 3.3.0` y `postgresql 42.7.15` (target Java 17).                                                                                                                                                    | La versión original (`3.0.5`) tiene CVEs `CRITICAL/HIGH` en Tomcat, Spring, Jackson y H2. Con la actualización, Trivy reporta **0 CVEs `CRITICAL/HIGH`**.                                    |
| **Persistencia multi-réplica** | Soporte para **PostgreSQL** en el perfil `prod` (`application-prod.properties`) con HikariCP y seed idempotente (`data-postgres.sql` con `ON CONFLICT DO NOTHING`), manteniendo H2 para ejecución local/tests (`data-h2.sql` con `MERGE INTO`).       | Con 2+ réplicas en Kubernetes, H2 en archivo local (`./test`) genera inconsistencia de estado entre pods y bloqueos de archivo; además un `INSERT` simple fallaría al arrancar la segunda réplica. |
| **Probes y Observabilidad**     | Inclusión de `spring-boot-starter-actuator` y `micrometer-registry-prometheus` (`/api/actuator/health/liveness`, `/readiness`, `/prometheus`) + `server.shutdown=graceful` (30s) y compresión HTTP.                                                        | Permite healthchecks reales en Docker/Kubernetes, *zero-downtime* durante *Rolling Updates* y recolección de métricas en Prometheus.                                                                 |
| **Calidad y pruebas**           | Corrección de inyección por constructor en `UserMapper`, manejo seguro de `null` en `RestResponseEntityExceptionHandler`, limpieza de `${PORT:8000}` y ampliación a **17 pruebas** JUnit 5 / MockMvc (CRUD, 404, 400 duplicado, validaciones y probes). | Cobertura con **JaCoCo (88.1% en el bundle verificado, gate >= 75%)** y análisis estático con **Checkstyle + SpotBugs/FindSecBugs** (0 violaciones / 0 bugs).                                |

---

## 2. Arquitectura y Diagramas

### Arquitectura de despliegue en Kubernetes (Producción / Local)

```mermaid
flowchart LR
    Client["Cliente / Consumidor API"] -->|HTTPS / TLS| DNS["DNS + cert-manager\n(Let's Encrypt)"]
    DNS --> Ingress["Ingress Controller (NGINX)\nPath: /api · Rate Limit"]

    subgraph K8S["Kubernetes Cluster (AKS / Local)"]
        Ingress --> SVC["Service ClusterIP :80 -> :8000"]

        subgraph NS["Namespace: devsu-demo"]
            SVC --> Pod1["Pod 1: devsu-demo-java\nNon-root 1001 · RO rootfs\nLiveness/Readiness Probes"]
            SVC --> Pod2["Pod 2..N: devsu-demo-java\nNon-root 1001 · RO rootfs\nLiveness/Readiness Probes"]

            HPA["HPA (autoscaling/v2)\nmin: 2 · max: 6\nCPU 70% / Mem 80%"] -.->|Escala| Pod1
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

### Flujo del Pipeline DevSecOps (GitHub Actions)

```mermaid
flowchart LR
    A["Push / PR\n(main, develop)"] --> B["1. Build & Quality\nMaven compile · 17 Tests\nJaCoCo >=75% · Checkstyle\nSpotBugs + FindSecBugs\nSonarCloud (opcional)"]
    A --> C["2. Security & IaC\nTrivy FS (SCA + Secrets)\nTrivy Config (Docker/Helm/TF)\nHelm Lint · Terraform Validate"]
    B --> D["3. Container Build & Scan\nDocker Buildx Multi-stage\nTrivy Image Scan\n(Gate: 0 CRITICAL/HIGH)"]
    C --> D
    D -->|main / develop| E["Push GHCR\nTag inmutable sha-xxxxxxx\n+ latest en main"]
    E -->|main / manual| F["4. Deploy Kubernetes\nHelm upgrade --install --atomic\nAKS/EKS (si KUBE_CONFIG_DATA)\no Kind efímero en CI"]
    F --> G["Rollout Check &\nSmoke Tests HTTP\n(/actuator/health + CRUD /users)"]
```

---

## 3. Estructura del Proyecto

```text
.
├── .github/workflows/
│   └── ci-cd.yml                     # Pipeline DevSecOps completo (Build, Tests, SAST, Trivy, GHCR, K8s)
├── config/
│   ├── checkstyle/checkstyle.xml     # Reglas de estilo y calidad de código
│   └── spotbugs/exclude.xml          # Filtros de falsos positivos para SpotBugs / FindSecBugs
├── docs/evidence/
│   └── local-verification.md         # Resultados reales de Maven, JaCoCo, Trivy, Docker, Helm y Terraform
├── helm/
│   ├── devsu-demo-java/              # Helm Chart v3 productivo (Deployment, HPA, PDB, Ingress, NetPol, etc.)
│   │   ├── Chart.yaml
│   │   ├── values.yaml
│   │   ├── values-local.yaml         # Valores para OrbStack / Minikube / Docker Desktop / Kind
│   │   ├── values-prod.yaml          # Valores de referencia para AKS / EKS + TLS + ExternalDNS + BD administrada
│   │   └── templates/
│   └── extras/
│       ├── cluster-issuer.yaml       # ClusterIssuer de cert-manager (Let's Encrypt) para TLS automático
│       └── secret-provider-class.yaml # Integración Azure Key Vault Secrets Store CSI Driver
├── infra/terraform/                  # IaC en Microsoft Azure (VNet, AKS + Cilium + OIDC, ACR, Key Vault)
├── src/                              # Código fuente Spring Boot 4 + suite de 17 tests
├── Dockerfile                        # Multi-stage build (Maven + JRE 17 Noble, no-root, healthcheck)
├── .dockerignore
├── docker-compose.yml                # Stack local rápido (App + PostgreSQL 16)
├── Makefile                          # Atajos para build, tests, Docker, Helm y Terraform
└── pom.xml
```

---

## 4. Dockerización

El [`Dockerfile`](Dockerfile) aplica un build **multi-stage** compatible con arquitecturas `amd64` y `arm64`:

1. **Stage `builder` (`maven:3.9-eclipse-temurin-17`):** Copia `pom.xml` por separado para aprovechar caché de dependencias (`dependency:go-offline`) antes de compilar el JAR.
2. **Stage `runtime` (`eclipse-temurin:17-jre-noble`):**
   - Ejecuta `apt-get upgrade` para mantener el SO sin CVEs `CRITICAL/HIGH`.
   - Crea y usa el usuario sin privilegios `appuser` (`UID 1001`, `GID 1001`), con permisos explícitos sobre `/app/data` (para H2 en ejecución standalone).
   - Configura `JAVA_OPTS` conscientes de cgroups (`-XX:MaxRAMPercentage=75.0 -XX:+UseG1GC`).
   - Arranca con `exec java ...` para que la JVM sea **PID 1** y reciba `SIGTERM` de Kubernetes durante el *graceful shutdown*.
   - Define `HEALTHCHECK` sobre `/api/actuator/health` y expone el puerto `8000` (configurable vía `PORT`).

### Ejecución rápida con Docker / Docker Compose

```bash
# Opción 1: App + PostgreSQL 16 (perfil prod)
make compose-up
curl http://localhost:8000/api/actuator/health
curl http://localhost:8000/api/users
# Swagger UI: http://localhost:8000/api/swagger-ui/index.html

# Detener y limpiar volúmenes
make compose-down

# Opción 2: Imagen standalone (usa H2 en /app/data/test)
make docker-build
make docker-run
```

---

## 5. Despliegue en Kubernetes (Helm Chart v3)

Elegí empaquetar los manifiestos como un **Helm Chart (`helm/devsu-demo-java`)** con separación clara de valores por entorno (`values-local.yaml` y `values-prod.yaml`), manteniendo un único origen de verdad para local, CI y producción.

### Recursos incluidos

- **Deployment:** Mínimo **2 réplicas** (`replicaCount: 2`, 3 en prod), estrategia `RollingUpdate` (`maxUnavailable: 0`, `maxSurge: 1`), `startupProbe` / `readinessProbe` / `livenessProbe`, `requests`/`limits`, `topologySpreadConstraints` + `podAntiAffinity`, `terminationGracePeriodSeconds: 45`, anotaciones `checksum/config` y `checksum/secret` para recargar pods automáticamente cuando cambie la configuración, y hardening completo (`runAsNonRoot: true`, `readOnlyRootFilesystem: true`, `allowPrivilegeEscalation: false`, `capabilities.drop: [ALL]`, `seccompProfile: RuntimeDefault`).
- **HorizontalPodAutoscaler (`autoscaling/v2`):** Escala entre 2 y 6 réplicas (3–10 en prod) según CPU (70%) y Memoria (80%), con ventana de estabilización de `scaleDown` (300s) para evitar *flapping*.
- **PodDisruptionBudget (`policy/v1`):** `minAvailable: 1` (2 en prod) para proteger disponibilidad ante drenajes de nodos o upgrades del cluster.
- **ConfigMap y Secret:** Separación estricta de variables no sensibles y credenciales. En `values-prod.yaml` soporta `secrets.existingSecret` para consumir secretos sincronizados desde **Azure Key Vault CSI / External Secrets Operator** sin versionar credenciales.
- **Service (`ClusterIP`) e Ingress (`networking.k8s.io/v1`):** Enrutamiento de `/api` vía NGINX Ingress con límites de RPS, timeouts configurados y soporte TLS (`cert-manager`).
- **NetworkPolicy:** Dos políticas segmentadas por etiqueta `app.kubernetes.io/component`: la política de `api` restringe tráfico entrante al Ingress Controller, namespace `monitoring` y mismo namespace en puerto `8000` (y salida solo a CoreDNS `53` y PostgreSQL `5432`); la política de `database` permite tráfico al puerto `5432` exclusivamente desde pods `component=api`.
- **ServiceAccount:** Dedicado por release con `automountServiceAccountToken: false`.
- **PostgreSQL StatefulSet (`postgresql.enabled`):** Habilitado en entornos locales/CI con PVC persistente y `readOnlyRootFilesystem: true`; deshabilitado en `values-prod.yaml` para apuntar a una base de datos gestionada (Azure Database for PostgreSQL Flexible Server / RDS).

### Despliegue en Kubernetes local (OrbStack / Minikube / Docker Desktop)

```bash
# 1. Construir imagen local
make docker-build
# (En Minikube, cargar la imagen con: minikube image load devsu-demo-java:local)

# 2. Validar chart y desplegar en namespace devsu-demo
make helm-lint
make helm-deploy-local

# 3. Verificar recursos
kubectl get pods,svc,ingress,hpa,pdb,cm,secret,netpol -n devsu-demo

# 4. Probar endpoints (port-forward o vía Ingress agregando 127.0.0.1 devsu-demo.local en /etc/hosts)
kubectl port-forward svc/devsu-demo-java 8000:80 -n devsu-demo
curl http://localhost:8000/api/actuator/health
curl http://localhost:8000/api/users
```

---

## 6. Pipeline CI/CD (GitHub Actions)

Definido en [`.github/workflows/ci-cd.yml`](.github/workflows/ci-cd.yml). Todos los gates obligatorios corren sin requerir credenciales externas para que el repositorio público sea 100% reproducible desde el primer push:

1. **`build-and-quality`:** Compilación Maven, 17 pruebas JUnit 5/MockMvc, reporte y Quality Gate de cobertura **JaCoCo (>= 75%)**, **Checkstyle**, **SpotBugs + FindSecBugs** y paso opcional de **SonarCloud** (se activa automáticamente si se configuran `SONAR_TOKEN`, `SONAR_ORG` y `SONAR_PROJECT_KEY`). Publica resumen en el *Job Summary* y sube reportes como artefactos.
2. **`security-and-iac-validation`:** Escaneo **Trivy** de dependencias/secretos (`fs`) y misconfiguraciones (`config`) sobre Dockerfile, Helm y Terraform (bloqueante en `CRITICAL/HIGH`), más `helm lint`, `helm template`, `terraform fmt -check` y `terraform validate`.
3. **`docker-build-and-push`:** Construye la imagen con Docker Buildx, la escanea con **Trivy antes de subirla** (`exit-code: 1` ante `CRITICAL/HIGH` con fix) y publica en **GHCR (`ghcr.io`)** con tag inmutable `sha-<commit>` (más `latest` en `main`) autenticando con `GITHUB_TOKEN`.
4. **`deploy-kubernetes`:**
   - **Modo Cloud (AKS / EKS):** Si el secreto `KUBE_CONFIG_DATA` (kubeconfig en base64) está configurado en GitHub, despliega con `helm upgrade --install --atomic` usando `values-prod.yaml`.
   - **Modo CI efímero (por defecto):** Si no hay un cluster remoto configurado, levanta un cluster Kubernetes real con **Kind** dentro del runner, carga la imagen recién publicada, instala el Helm Chart completo (2 réplicas + PostgreSQL + ConfigMap + Secret + HPA + PDB + Ingress + NetworkPolicy), verifica `kubectl rollout status` y ejecuta **smoke tests HTTP** (health + GET/POST/GET persistido entre réplicas).

> **Evidencia de ejecución:**
> - **Ejecución pública en verde (4/4 jobs):** [GitHub Actions Run #50534886340](https://github.com/cclozano/prueba-tecnica/actions/runs/50534886340) (Build/Tests/SAST/JaCoCo, Trivy SCA/IaC + Helm/Terraform, Docker Build/Scan/Push GHCR y despliegue real en Kubernetes con smoke tests).
> - **Detalle de pruebas locales y salida de Kubernetes:** [`docs/evidence/local-verification.md`](docs/evidence/local-verification.md).

---

## 7. Infraestructura como Código — Puntos Extra (Terraform en Azure)

En [`infra/terraform/`](infra/terraform/) se incluye el código Terraform para aprovisionar el entorno productivo en **Microsoft Azure**:

- **Red:** Virtual Network (`10.20.0.0/16`) con subred dedicada para nodos AKS (`snet-aks-nodes`), subred privada para capa de datos (`snet-data-private`) y NSG.
- **AKS:** Cluster administrado con **Azure CNI Overlay + Cilium** (soporte nativo de `NetworkPolicy`), **Cluster Autoscaler** (2–4 nodos), **RBAC**, **OIDC Issuer + Workload Identity**, **Key Vault Secrets Provider CSI** con rotación automática, restricción de acceso al API Server (`authorized_ip_ranges`) y **Container Insights (Log Analytics)**.
- **ACR:** Registro privado con cuenta admin deshabilitada (`admin_enabled = false`) y permiso `AcrPull` asignado a la Managed Identity del kubelet de AKS.
- **Key Vault:** Autorización RBAC, *soft delete*, *purge protection*, ACLs de red y permiso `Key Vault Secrets User` para el CSI Driver de AKS.

Instrucciones de ejecución y captura de salidas (`apply` / `output`) en [`infra/terraform/README.md`](infra/terraform/README.md).

---

## 8. Consideraciones adicionales para Producción

Además de los recursos incluidos en el repositorio, para llevar este servicio a un entorno productivo corporativo contemplaría:

- **DNS y TLS automático:** Integración con `external-dns` contra Azure DNS / Route53 (anotación `external-dns.alpha.kubernetes.io/hostname` incluida en [`values-prod.yaml`](helm/devsu-demo-java/values-prod.yaml)) y `cert-manager` con Let's Encrypt ([`helm/extras/cluster-issuer.yaml`](helm/extras/cluster-issuer.yaml)).
- **Gestión de secretos sin credenciales en Git:** Uso del **Secrets Store CSI Driver** (habilitado en `aks.tf`) sincronizado con Azure Key Vault mediante [`helm/extras/secret-provider-class.yaml`](helm/extras/secret-provider-class.yaml), generando el Secret referenciado por `secrets.existingSecret` en `values-prod.yaml`.
- **Evolución a GitOps:** Separar el repositorio de manifiestos/valores y delegar la reconciliación del cluster a **ArgoCD** (el pipeline de CI solo actualiza el tag inmutable en `values.yaml`), eliminando la necesidad de exponer `kubeconfig` en GitHub Actions.
- **Observabilidad y monitoreo de JVM:** Recolectar `/api/actuator/prometheus` con Prometheus/Grafana o Azure Monitor, añadir trazas distribuidas con **OpenTelemetry** y monitorear `container_cpu_cfs_throttled_seconds_total` para ajustar `limits.cpu` si apareciera *CPU throttling* bajo carga real.
- **Base de datos gestionada y migraciones:** Reemplazar `ddl-auto=update` por migraciones versionadas con **Flyway/Liquibase** sobre Azure Database for PostgreSQL Flexible Server con HA y backups automáticos.

---

## 9. Alcance y aclaraciones al evaluador

- **Endpoint público y `terraform apply` en nube:** Para no mantener costos recurrentes de un cluster AKS encendido en una suscripción personal, el despliegue de Kubernetes se valida de forma completamente real y reproducible en entorno local (`Helm`) y dentro de **GitHub Actions (cluster Kind efímero)** en cada ejecución sobre `main`. El código Terraform de Azure está validado con `terraform fmt`, `terraform validate` y `Trivy config` (0 hallazgos `CRITICAL/HIGH`), listo para ejecutar `terraform apply` y conectar el pipeline al cluster AKS configurando el secreto `KUBE_CONFIG_DATA`.
- **SonarCloud:** El paso en GitHub Actions está integrado de manera condicional (`SONAR_TOKEN`) para que el pipeline no falle si el repositorio se clona o ejecuta sin cuenta de SonarCloud; el análisis estático SAST/calidad obligatorio se ejecuta siempre con **Checkstyle + SpotBugs/FindSecBugs** y el escaneo de seguridad con **Trivy**.

---

## 10. Desarrollo local con Maven

```bash
# Compilar, correr 17 tests, verificar cobertura JaCoCo >=75% y análisis estático
make verify

# Ejecutar la aplicación localmente (puerto 8000, H2 en ./data/test)
mvn spring-boot:run
```
