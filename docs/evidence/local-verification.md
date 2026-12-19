# Evidencia de Verificación Local

Resultados reales obtenidos al ejecutar build, pruebas, análisis estático, escaneo de seguridad, contenedorización, Helm y validación de Terraform sobre el código en este repositorio.

---

## 1. Build, Pruebas Unitarias/Integración, Cobertura y SAST (`mvn -B clean verify`)

```text
[INFO] Tests run: 17, Failures: 0, Errors: 0, Skipped: 0
[INFO] --- jacoco:0.8.12:check (jacoco-check) @ demo ---
[INFO] Analyzed bundle 'demo' with 7 classes
[INFO] All coverage checks have been met.
[INFO] --- checkstyle:3.6.0:check (checkstyle-validate) @ demo ---
[INFO] You have 0 Checkstyle violations.
[INFO] --- spotbugs:4.8.6.6:check (spotbugs-check) @ demo ---
[INFO] BugInstance size is 0
[INFO] Error size is 0
[INFO] No errors/warnings found
[INFO] BUILD SUCCESS
```

### Detalle de Cobertura (JaCoCo)

| Clase | Líneas Cubiertas | Líneas Totales | Cobertura |
| :--- | ---: | ---: | ---: |
| `UserController` | 6 | 6 | 100.0% |
| `UserServiceImpl` | 14 | 14 | 100.0% |
| `UserMapper` | 5 | 5 | 100.0% |
| `ModelMapperConfig` | 2 | 2 | 100.0% |
| `RestResponseEntityExceptionHandler` | 21 | 24 | 87.5% |
| `BadRequestException` | 2 | 4 | 50.0% |
| `ResourceNotFoundException` | 2 | 4 | 50.0% |
| `DemoJavaApplication` (excluida del gate) | 1 | 3 | 33.3% |
| **Total (bundle verificado)** | **52** | **59** | **88.1%** |

---

## 2. Escaneo de Seguridad Shift-Left (Trivy)

### Dependencias, Secretos e IaC (`trivy fs` y `trivy config`)

```text
trivy fs --scanners vuln,secret --severity CRITICAL,HIGH --ignore-unfixed --exit-code 1 .
-> Exit code: 0 (0 CRITICAL, 0 HIGH, 0 secrets)

trivy config --severity CRITICAL,HIGH --exit-code 1 .
-> Detected config files: 13 (Dockerfile, Helm Chart, Terraform)
-> Exit code: 0 (0 CRITICAL, 0 HIGH)
```

### Imagen Docker Final (`devsu-demo-java:local`)

```text
devsu-demo-java:local (ubuntu 24.04)
====================================
Total: 0 (HIGH: 0, CRITICAL: 0)
-> Exit code: 0
```

> Nota: Durante el escaneo inicial se detectaron CVEs `CRITICAL/HIGH` en versiones anteriores de Spring Boot 3.x / Tomcat / `pgjdbc` y `busybox`. Se mitigaron actualizando el stack a **Spring Boot 4.0.11**, **`postgresql 42.7.15`** y base runtime **`eclipse-temurin:17-jre-noble`** con `apt-get upgrade`, además de endurecer `readOnlyRootFilesystem: true` en PostgreSQL y `authorized_ip_ranges` en AKS.

---

## 3. Pruebas Funcionales en Contenedores (`docker compose up -d`)

Ejecutado con perfil `prod` conectado a `postgres:16-alpine` y contenedor corriendo como usuario no-root:

```text
=== CONTAINER USER ===
uid=1001(appuser) gid=1001(appgroup) groups=1001(appgroup)

=== HEALTH / PROBES ===
GET /api/actuator/health           -> {"groups":["liveness","readiness"],"status":"UP"}
GET /api/actuator/health/liveness  -> {"status":"UP"}
GET /api/actuator/health/readiness -> {"status":"UP"}

=== PROMETHEUS METRICS ===
GET /api/actuator/prometheus       -> 200 OK (jvm_memory_used_bytes, http_server_requests_seconds_count, ...)

=== USERS API ===
GET  /api/users     -> [{"id":1,"dni":"0123456789","name":"usuario 1"},{"id":2,"dni":"0234567891","name":"usuario 2"},{"id":3,"dni":"0345678912","name":"usuario 3"}]
POST /api/users     -> {"id":4,"dni":"0912345678","name":"Carlos Lozano"} (HTTP 201)
GET  /api/users/4   -> {"id":4,"dni":"0912345678","name":"Carlos Lozano"} (HTTP 200)
GET  /api/users/999 -> {"errors":["User not found: 999"]} (HTTP 404)
GET  /api/swagger-ui/index.html -> HTTP 200
```

También se validó el arranque con sistema de archivos raíz en solo lectura (`--read-only` + `tmpfs` en `/tmp`, `/app/data` y `/var/run/postgresql`) replicando el `securityContext` productivo de Kubernetes:
- `devsu-demo-java:local`: arrancó con PID 1 bajo `appuser` en ~2.0s.
- `postgres:16-alpine`: `/run/postgresql:5432 - accepting connections` corriendo como `uid=70`.

---

## 4. Validación de Helm Chart y Terraform IaC

```text
helm lint ./helm/devsu-demo-java                                   -> 1 chart(s) linted, 0 chart(s) failed
helm lint ./helm/devsu-demo-java -f ./helm/devsu-demo-java/values-local.yaml -> 0 failed
helm lint ./helm/devsu-demo-java -f ./helm/devsu-demo-java/values-prod.yaml  -> 0 failed

terraform fmt -check -recursive                                    -> Exit code: 0
terraform init -backend=false && terraform validate                -> Success! The configuration is valid.
```

---

## 5. Evidencia de Pipeline CI/CD y Despliegue Real en Kubernetes (GitHub Actions)

- **Repositorio público:** https://github.com/cclozano/prueba-tecnica
- **Ejecución pública en verde (4/4 jobs):** https://github.com/cclozano/prueba-tecnica/actions/runs/50534886340

| Job | Estado | Duración | Resumen |
| :--- | :---: | ---: | :--- |
| `Build, Tests, SAST & Coverage` | ✓ | 44s | 17 tests OK, JaCoCo >= 75%, Checkstyle 0 violaciones, SpotBugs/FindSecBugs 0 bugs |
| `Security Scan (Trivy) & IaC Validation` | ✓ | 1m 03s | Trivy `fs`/`secret` y `config` (0 `CRITICAL/HIGH`), `helm lint`, `terraform fmt` & `validate` |
| `Docker Build, Trivy Image Scan & Push` | ✓ | 55s | Multi-stage build, Trivy Image Scan (0 `CRITICAL/HIGH`), push a `ghcr.io/cclozano/prueba-tecnica` |
| `Deploy to Kubernetes & Smoke Test` | ✓ | 1m 23s | Cluster Kind, Helm Chart (2 réplicas + PostgreSQL + HPA + PDB + Ingress + NetworkPolicy) + smoke tests HTTP |

### Salida real de Kubernetes (`kubectl get all,ingress,hpa,pdb,cm,secret,netpol -n devsu-demo`)

```text
deployment "devsu-demo-java" successfully rolled out

NAME                                   READY   STATUS    RESTARTS   AGE
pod/devsu-demo-java-6bc975857c-92rwg   1/1     Running   0          22s
pod/devsu-demo-java-6bc975857c-s7w6f   1/1     Running   0          22s
pod/devsu-demo-java-postgresql-0       1/1     Running   0          22s

NAME                                                  REFERENCE                    MINPODS   MAXPODS   REPLICAS
horizontalpodautoscaler.autoscaling/devsu-demo-java   Deployment/devsu-demo-java   2         4         2

NAME                                        CLASS   HOSTS              PORTS
ingress.networking.k8s.io/devsu-demo-java   nginx   devsu-demo.local   80

NAME                                         MIN AVAILABLE   ALLOWED DISRUPTIONS
poddisruptionbudget.policy/devsu-demo-java   1               1

NAME                                                         POD-SELECTOR
networkpolicy.networking.k8s.io/devsu-demo-java              app.kubernetes.io/component=api,...
networkpolicy.networking.k8s.io/devsu-demo-java-postgresql   app.kubernetes.io/component=database,...
```

### Salida real de Smoke Tests HTTP contra el Service en Kubernetes

```text
=== Health Check ===
{"groups":["liveness","readiness"],"status":"UP"}

=== GET /api/users (Initial seed) ===
[{"id":1,"dni":"0123456789","name":"usuario 1"},{"id":2,"dni":"0234567891","name":"usuario 2"},{"id":3,"dni":"0345678912","name":"usuario 3"}]

=== POST /api/users ===
{"id":7,"dni":"9997711697","name":"Smoke Test CI"}

=== GET /api/users/7 (Cross-replica persistence check) ===
{"id":7,"dni":"9997711697","name":"Smoke Test CI"}
```

> Si adicionalmente se aprovisiona la infraestructura en Azure con `terraform apply`, guardar las salidas en esta carpeta (`terraform-apply.log` y `terraform-output.log`).
