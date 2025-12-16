#!/usr/bin/env bash
set -euo pipefail

# ====== CONFIG ======
PHP_VERSIONS=("8.0" "8.1" "8.2" "8.3" "8.4")
EXTENSIONS=("mysql" "xml" "curl" "mbstring" "zip" "gd" "intl" "bcmath" "soap")
APP_ROOT="/var/www/app"     # change to your project path
SERVER_NAME="_"             # change to your domain (e.g., example.com)
NGINX_SITE="/etc/nginx/sites-available/app.conf"
NGINX_SITE_LINK="/etc/nginx/sites-enabled/app.conf"

# ====== LOGGING ======
ts() { date '+%Y-%m-%d %H:%M:%S'; }
if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
  BOLD=$'\033[1m'
  GREEN=$'\033[32m'
  YELLOW=$'\033[33m'
  RED=$'\033[31m'
  RESET=$'\033[0m'
else
  BOLD=""; GREEN=""; YELLOW=""; RED=""; RESET=""
fi
log() { printf "[%s] %b[INFO]%b %s\n" "$(ts)" "$GREEN" "$RESET" "$*"; }
warn() { printf "[%s] %b[WARN]%b %s\n" "$(ts)" "$YELLOW" "$RESET" "$*" >&2; }
error() { printf "[%s] %b[ERROR]%b %s\n" "$(ts)" "$RED" "$RESET" "$*" >&2; }

log "Update base packages"
sudo apt update
sudo apt install -y software-properties-common ca-certificates lsb-release apt-transport-https curl wget gnupg

log "Add Ondrej PPA for PHP"
sudo add-apt-repository -y ppa:ondrej/php
sudo apt update

log "Install PHP versions & common extensions"
for v in "${PHP_VERSIONS[@]}"; do
  log "Installing PHP ${v}"
  sudo apt install -y "php${v}" "php${v}-cli" "php${v}-fpm"
  for ext in "${EXTENSIONS[@]}"; do
    sudo apt install -y "php${v}-${ext}" || true
  done
done

log "Register PHP CLI with update-alternatives"
priority=80
for v in "${PHP_VERSIONS[@]}"; do
  sudo update-alternatives --install /usr/bin/php php "/usr/bin/php${v}" $priority
  ((priority++))
done

log "Install Nginx"
sudo apt install -y nginx

log "Create app root & index.php (if missing)"
if [ ! -d "$APP_ROOT/public" ]; then
  sudo mkdir -p "$APP_ROOT/public"
  echo "<?php phpinfo();" | sudo tee "$APP_ROOT/public/index.php" >/dev/null
fi
sudo chown -R $USER:www-data "$APP_ROOT"
sudo find "$APP_ROOT" -type d -exec chmod 775 {} \;
sudo find "$APP_ROOT" -type f -exec chmod 664 {} \;

log "Generate Nginx site config (${NGINX_SITE})"
sudo tee "$NGINX_SITE" >/dev/null <<NGINX
server {
    listen 80;
    server_name ${SERVER_NAME};

    root ${APP_ROOT}/public;
    index index.php index.html;

    # Laravel-friendly settings
    client_max_body_size 64M;
    sendfile on;
    charset utf-8;

    location / {
        try_files \$uri \$uri/ /index.php?\$query_string;
    }

    location ~ \.php\$ {
        include snippets/fastcgi-php.conf;
        # This socket can be switched by switch-php-web
        fastcgi_pass unix:/run/php/php8.3-fpm.sock;
    }

    location ~* \.(?:css|js|jpg|jpeg|gif|png|svg|webp|ico|woff2?)\$ {
        expires 7d;
        access_log off;
    }
}
NGINX

if [ ! -L "$NGINX_SITE_LINK" ]; then
  log "Create Nginx sites-enabled symlink (${NGINX_SITE_LINK})"
  sudo ln -s "$NGINX_SITE" "$NGINX_SITE_LINK"
fi

log "Install MySQL 8.4 LTS (Oracle APT repo)"
wget -O /tmp/mysql-apt-config.deb https://dev.mysql.com/get/mysql-apt-config_0.8.33-1_all.deb
# Preseed: select MySQL Server 8.4
sudo DEBIAN_FRONTEND=noninteractive dpkg -i /tmp/mysql-apt-config.deb || true
sudo sed -i 's/mysql-8.0/mysql-8.4/g' /etc/apt/sources.list.d/mysql.list || true
sudo apt update
sudo apt install -y mysql-server
sudo systemctl enable mysql
sudo systemctl start mysql

log "Enable & start PHP-FPM services"
for v in "${PHP_VERSIONS[@]}"; do
  sudo systemctl enable "php${v}-fpm"
  sudo systemctl start "php${v}-fpm"
done

log "Restart Nginx"
sudo systemctl enable nginx
sudo systemctl restart nginx

# ====== switch-php (CLI) helper ======
log "Create /usr/local/bin/switch-php (CLI)"
sudo tee /usr/local/bin/switch-php >/dev/null <<'BASH'
#!/usr/bin/env bash
set -e
ts() { date '+%Y-%m-%d %H:%M:%S'; }
if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
  GREEN=$'\033[32m'
  RED=$'\033[31m'
  RESET=$'\033[0m'
else
  GREEN=""; RED=""; RESET=""
fi
info() { printf "[%s] %b[INFO]%b %s\n" "$(ts)" "$GREEN" "$RESET" "$*"; }
err() { printf "[%s] %b[ERROR]%b %s\n" "$(ts)" "$RED" "$RESET" "$*" >&2; }
if [ -z "${1:-}" ]; then
  echo "Usage: switch-php <8.0|8.1|8.2|8.3|8.4>"
  exit 1
fi
VER="$1"
if [ ! -x "/usr/bin/php${VER}" ]; then
  err "php${VER} not found. Install it first."
  exit 1
fi
# find priority dynamically: 80 + minor
MINOR="${VER#8.}"
PRIORITY=$((80 + MINOR))
sudo update-alternatives --install /usr/bin/php php "/usr/bin/php${VER}" "${PRIORITY}"
sudo update-alternatives --set php "/usr/bin/php${VER}"
info "Switched CLI to php${VER}"
php -v
BASH
sudo chmod +x /usr/local/bin/switch-php

# ====== switch-php-web (Nginx) helper ======
log "Create /usr/local/bin/switch-php-web (Nginx PHP-FPM)"
sudo tee /usr/local/bin/switch-php-web >/dev/null <<'BASH'
#!/usr/bin/env bash
set -e
ts() { date '+%Y-%m-%d %H:%M:%S'; }
if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
  GREEN=$'\033[32m'
  RED=$'\033[31m'
  YELLOW=$'\033[33m'
  RESET=$'\033[0m'
else
  GREEN=""; RED=""; YELLOW=""; RESET=""
fi
info() { printf "[%s] %b[INFO]%b %s\n" "$(ts)" "$GREEN" "$RESET" "$*"; }
err() { printf "[%s] %b[ERROR]%b %s\n" "$(ts)" "$RED" "$RESET" "$*" >&2; }
if [ -z "${1:-}" ]; then
  echo "Usage: switch-php-web <8.0|8.1|8.2|8.3|8.4> [site_path]"
  echo "Default site_path: /etc/nginx/sites-available/app.conf"
  exit 1
fi
VER="$1"
SITE="${2:-/etc/nginx/sites-available/app.conf}"
SOCK="/run/php/php${VER}-fpm.sock"

if [ ! -S "$SOCK" ]; then
  err "FPM socket $SOCK not found. Make sure php${VER}-fpm is installed & running."
  exit 1
fi

if [ ! -f "$SITE" ]; then
  err "Nginx site config not found: $SITE"
  exit 1
fi

sudo sed -i -E "s|fastcgi_pass unix:/run/php/php[0-9]\.[0-9]-fpm\.sock;|fastcgi_pass unix:${SOCK};|g" "$SITE"
sudo systemctl reload php${VER}-fpm || true
sudo nginx -t
sudo systemctl reload nginx
info "Switched Nginx to PHP-FPM ${VER} (${SOCK})"
BASH
sudo chmod +x /usr/local/bin/switch-php-web

log "All done!"
log "CLI switch example:   switch-php 8.4"
log "Nginx switch example: switch-php-web 8.4  # then check: curl -I http://localhost"
