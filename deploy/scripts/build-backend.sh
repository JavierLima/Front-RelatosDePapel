#!/usr/bin/env bash
# Construye y arranca el backend de backend/ en una instancia Ubuntu 24.04
# (base de la AMI de la capa de aplicación, detrás del ALB interno).
#
# Uso (desde la raíz del repositorio, con .env.aws ya relleno):
#   cp .env.aws.example .env.aws && nano .env.aws
#   sudo ./deploy/scripts/build-backend.sh
#
# Compila los 6 microservicios con Maven dentro de un contenedor
# maven:3.9-eclipse-temurin-21 (los Dockerfiles copian target/*.jar) y levanta
# docker-compose.aws.yml. Los contenedores tienen restart: always, así que la AMI
# creada a partir de esta instancia arranca el backend sola.
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
    echo "Ejecuta el script con sudo." >&2
    exit 1
fi

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
COMPOSE_FILE=docker-compose.aws.yml
ENV_FILE=.env.aws
MAVEN_IMAGE=maven:3.9-eclipse-temurin-21
SERVICES=(eureka-server catalogue users comms orders api-gateway)

cd "$REPO_DIR"

if [[ ! -f "$ENV_FILE" ]]; then
    echo "Falta $ENV_FILE. Copia .env.aws.example a $ENV_FILE y rellénalo." >&2
    exit 1
fi
chmod 600 "$ENV_FILE"

export DEBIAN_FRONTEND=noninteractive

echo "==> Instalando docker.io, docker-compose-v2 y git"
apt-get update -y
apt-get install -y docker.io docker-compose-v2 git
# Docker arranca con la instancia y, con restart: always, levanta los
# contenedores solo: una instancia lanzada desde la AMI no necesita este script.
systemctl enable --now containerd docker
systemctl is-enabled --quiet docker || { echo "docker.service no quedó habilitado" >&2; exit 1; }

echo "==> Validando ${COMPOSE_FILE}"
docker compose -f "$COMPOSE_FILE" --env-file "$ENV_FILE" config --quiet

echo "==> Compilando los microservicios con ${MAVEN_IMAGE}"
mkdir -p /root/.m2
docker run --rm \
    -v "$REPO_DIR/backend":/build \
    -v /root/.m2:/root/.m2 \
    -w /build \
    "$MAVEN_IMAGE" \
    bash -c 'set -e; for s in "$@"; do echo "--- $s"; mvn -B -q -f "$s/pom.xml" clean package -DskipTests; done' \
    _ "${SERVICES[@]}"

for s in "${SERVICES[@]}"; do
    if ! ls backend/"$s"/target/*.jar >/dev/null 2>&1; then
        echo "No se ha generado el JAR de $s" >&2
        exit 1
    fi
done

echo "==> Construyendo imágenes y levantando el backend"
docker compose -f "$COMPOSE_FILE" --env-file "$ENV_FILE" up -d --build
docker compose -f "$COMPOSE_FILE" --env-file "$ENV_FILE" ps

cat <<'EOF'

Listo. Los servicios tardan 1-2 minutos en registrarse en Eureka. Comprobaciones:

  # Estado y registros
  sudo docker compose -f docker-compose.aws.yml --env-file .env.aws ps
  sudo docker compose -f docker-compose.aws.yml --env-file .env.aws logs -f api-gateway catalogue

  # Gateway -> catalogue (devuelve [] hasta cargar los libros)
  curl -i http://localhost:8080/api/books

  # Handshake WebSocket gateway -> comms (espera "101 Switching Protocols")
  curl -i --http1.1 -N --max-time 5 \
       -H "Connection: Upgrade" -H "Upgrade: websocket" \
       -H "Sec-WebSocket-Version: 13" -H "Sec-WebSocket-Key: SGVsbG9Xb3JsZDEyMzQ1Ng==" \
       http://localhost:8080/ws/support

  # Carga de libros (una sola vez, contra RDS): ver deploy/sql/seed-catalogue.sql

  # Arranque automático (lo que heredará la AMI)
  systemctl is-enabled docker
  sudo docker inspect -f '{{.Name}} {{.HostConfig.RestartPolicy.Name}}' $(sudo docker ps -aq)

Antes de crear la AMI no ejecutes "docker compose down": borraría los contenedores
y la instancia lanzada desde la AMI no tendría nada que arrancar.
EOF
