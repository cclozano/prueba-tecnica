# syntax=docker/dockerfile:1

# ==============================================================================
# Stage 1: Build (Maven + JDK 17, multi-arch amd64/arm64)
# ==============================================================================
FROM maven:3.9-eclipse-temurin-17 AS builder

WORKDIR /build

# Copiamos primero el pom.xml para aprovechar cache de dependencias en Docker
COPY pom.xml .
RUN mvn -B dependency:go-offline

COPY config ./config
COPY src ./src
RUN mvn -B package -DskipTests

# ==============================================================================
# Stage 2: Runtime (JRE 17 Ubuntu 24.04 Noble multi-arch, usuario no-root)
# ==============================================================================
FROM eclipse-temurin:17-jre-noble AS runtime

LABEL org.opencontainers.image.title="devsu-demo-java" \
      org.opencontainers.image.description="Devsu DevOps Technical Test - Spring Boot Users API" \
      org.opencontainers.image.authors="Carlos Lozano Vergara"

# Actualizamos paquetes base para mitigar CVEs del SO y creamos usuario sin privilegios
RUN apt-get update \
    && apt-get upgrade -y --no-install-recommends \
    && apt-get install -y --no-install-recommends curl tzdata \
    && rm -rf /var/lib/apt/lists/* \
    && groupadd -r -g 1001 appgroup \
    && useradd -r -u 1001 -g appgroup -M -s /usr/sbin/nologin appuser

WORKDIR /app

# Directorio con permisos explícitos para persistencia H2 local y archivos temporales
RUN mkdir -p /app/data /tmp \
    && chown -R 1001:1001 /app

COPY --from=builder --chown=1001:1001 /build/target/demo-*.jar /app/app.jar

USER 1001:1001

ENV PORT=8000 \
    SPRING_PROFILES_ACTIVE=default \
    NAME_DB=jdbc:h2:file:/app/data/test \
    TZ=America/Guayaquil \
    JAVA_OPTS="-XX:MaxRAMPercentage=75.0 -XX:InitialRAMPercentage=50.0 -XX:+UseG1GC -Djava.security.egd=file:/dev/./urandom"

EXPOSE 8000

HEALTHCHECK --interval=30s --timeout=5s --start-period=30s --retries=3 \
    CMD curl -fsS http://127.0.0.1:${PORT}/api/actuator/health || exit 1

# exec garantiza que la JVM sea PID 1 y reciba SIGTERM para graceful shutdown en K8s
ENTRYPOINT ["sh", "-c", "exec java $JAVA_OPTS -Duser.timezone=$TZ -jar /app/app.jar"]
