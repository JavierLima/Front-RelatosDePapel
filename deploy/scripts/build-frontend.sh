#!/usr/bin/env bash
# Construye la capa web en una instancia Ubuntu 24.04 (base de la AMI del ASG).
#
# Uso (desde la raíz del repositorio):
#   sudo ./deploy/scripts/build-frontend.sh internal-alb-back-xxxx.us-east-1.elb.amazonaws.com
#
# Instala Nginx, git y Node.js 22 (NodeSource); compila la SPA con .env.production
# (rutas relativas, mismo origen) y configura Nginx como proxy inverso de /api/ y /ws/
# hacia el ALB interno.
set -euo pipefail

if [[ $# -ne 1 || -z "$1" ]]; then
    echo "Uso: $0 <DNS_ALB_INTERNO>" >&2
    exit 1
fi
ALB_DNS="$1"

# Solo un nombre de host: sin esquema, puerto, ruta ni caracteres raros.
if [[ ! "$ALB_DNS" =~ ^[A-Za-z0-9.-]+$ ]]; then
    echo "DNS no válido: '$ALB_DNS' (pasa solo el nombre, sin http:// ni barra final)" >&2
    exit 1
fi

if [[ $EUID -ne 0 ]]; then
    echo "Ejecuta el script con sudo." >&2
    exit 1
fi

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
WEB_ROOT=/usr/share/nginx/html
SITE_AVAILABLE=/etc/nginx/sites-available/relatos
SITE_ENABLED=/etc/nginx/sites-enabled/relatos
NODE_MAJOR=22

export DEBIAN_FRONTEND=noninteractive

echo "==> Instalando paquetes base (nginx, git, curl)"
apt-get update -y
apt-get install -y ca-certificates curl gnupg git nginx

echo "==> Instalando Node.js ${NODE_MAJOR} (NodeSource)"
if ! command -v node >/dev/null 2>&1 || [[ "$(node -p 'process.versions.node.split(".")[0]')" != "$NODE_MAJOR" ]]; then
    curl -fsSL "https://deb.nodesource.com/setup_${NODE_MAJOR}.x" | bash -
    apt-get install -y nodejs
fi
echo "node $(node --version) / npm $(npm --version)"

echo "==> Compilando la SPA (npm ci && npm run build)"
cd "$REPO_DIR"
if [[ -f .env ]]; then
    echo "AVISO: existe .env en el repo; Vite lo carga además de .env.production." >&2
fi
npm ci
npm run build

echo "==> Publicando dist/ en ${WEB_ROOT}"
mkdir -p "$WEB_ROOT"
find "$WEB_ROOT" -mindepth 1 -delete
cp -r dist/. "$WEB_ROOT"/
chown -R root:root "$WEB_ROOT"
find "$WEB_ROOT" -type d -exec chmod 755 {} +
find "$WEB_ROOT" -type f -exec chmod 644 {} +

echo "==> Generando ${SITE_AVAILABLE} con ALB interno = ${ALB_DNS}"
sed "s/ALB_INTERNO_DNS/${ALB_DNS}/g" deploy/nginx/relatos.conf > "$SITE_AVAILABLE"
if grep -q "ALB_INTERNO_DNS" "$SITE_AVAILABLE"; then
    echo "No se ha sustituido el marcador ALB_INTERNO_DNS" >&2
    exit 1
fi

echo "==> Activando el sitio"
rm -f /etc/nginx/sites-enabled/default
ln -sfn "$SITE_AVAILABLE" "$SITE_ENABLED"

nginx -t
systemctl enable nginx
systemctl reload nginx 2>/dev/null || systemctl restart nginx

cat <<EOF

Listo. Comprobaciones (desde esta instancia):

  # SPA y health check local
  curl -i http://localhost/
  curl -i http://localhost/health
  curl -i http://localhost/home            # debe devolver index.html (200)

  # Proxy hacia el ALB interno -> api-gateway -> catalogue
  curl -i http://localhost/api/books

  # Resolución del ALB interno con el DNS de la VPC
  getent hosts ${ALB_DNS}

  # Handshake WebSocket hacia comms (espera "101 Switching Protocols")
  curl -i --http1.1 -N --max-time 5 \\
       -H "Connection: Upgrade" -H "Upgrade: websocket" \\
       -H "Sec-WebSocket-Version: 13" -H "Sec-WebSocket-Key: SGVsbG9Xb3JsZDEyMzQ1Ng==" \\
       http://localhost/ws/support

  # Registros de Nginx
  sudo tail -f /var/log/nginx/access.log /var/log/nginx/error.log
EOF
