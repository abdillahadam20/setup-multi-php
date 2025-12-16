#!/usr/bin/env bash
set -euo pipefail

# ====== CONFIG ======
PHP_VERSIONS=("8.0" "8.1" "8.2" "8.3" "8.4")
EXTENSIONS=("mysql" "xml" "curl" "mbstring" "zip" "gd" "intl" "bcmath" "soap")
APP_ROOT="/var/www/app"     # ubah ke path project kamu
SERVER_NAME="_"             # ubah ke domain kamu (mis. example.com)
NGINX_SITE="/etc/nginx/sites-available/app.conf"
NGINX_SITE_LINK="/etc/nginx/sites-enabled/app.conf"

echo ">>> Update base packages"
sudo apt update
sudo apt install -y software-properties-common ca-certificates lsb-release apt-transport-https curl wget gnupg

echo ">>> Add Ondrej PPA for PHP"
sudo add-apt-repository -y ppa:ondrej/php
sudo apt update

echo ">>> Install PHP versions & common extensions"
for v in "${PHP_VERSIONS[@]}"; do
  echo "---- Installing PHP ${v}"
  sudo apt install -y "php${v}" "php${v}-cli" "php${v}-fpm"
  for ext in "${EXTENSIONS[@]}"; do
    sudo apt install -y "php${v}-${ext}" || true
  done
done

echo ">>> Register PHP CLI with update-alternatives"
priority=80
for v in "${PHP_VERSIONS[@]}"; do
  sudo update-alternatives --install /usr/bin/php php "/usr/bin/php${v}" $priority
  ((priority++))
done

echo ">>> Install Nginx"
sudo apt install -y nginx

echo ">>> Create app root & index.php (if missing)"
if [ ! -d "$APP_ROOT/public" ]; then
  sudo mkdir -p "$APP_ROOT/public"
  echo "<?php phpinfo();" | sudo tee "$APP_ROOT/public/index.php" >/dev/null
fi
sudo chown -R $USER:www-data "$APP_ROOT"
sudo find "$APP_ROOT" -type d -exec chmod 775 {} \;
sudo find "$APP_ROOT" -type f -exec chmod 664 {} \;

echo ">>> Generate Nginx site config (${NGINX_SITE})"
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
        # SOCKET ini akan diubah oleh switch-php-web
        fastcgi_pass unix:/run/php/php8.3-fpm.sock;
    }

    location ~* \.(?:css|js|jpg|jpeg|gif|png|svg|webp|ico|woff2?)\$ {
        expires 7d;
        access_log off;
    }
}
NGINX

if [ ! -L "$NGINX_SITE_LINK" ]; then
  sudo ln -s "$NGINX_SITE" "$NGINX_SITE_LINK"
fi

echo ">>> Install MySQL 8.4 LTS (Oracle APT repo)"
wget -O /tmp/mysql-apt-config.deb https://dev.mysql.com/get/mysql-apt-config_0.8.33-1_all.deb
# Preseed: pilih MySQL Server 8.4
sudo DEBIAN_FRONTEND=noninteractive dpkg -i /tmp/mysql-apt-config.deb || true
sudo sed -i 's/mysql-8.0/mysql-8.4/g' /etc/apt/sources.list.d/mysql.list || true
sudo apt update
sudo apt install -y mysql-server
sudo systemctl enable mysql
sudo systemctl start mysql

echo ">>> Enable & start PHP-FPM services"
for v in "${PHP_VERSIONS[@]}"; do
  sudo systemctl enable "php${v}-fpm"
  sudo systemctl start "php${v}-fpm"
done

echo ">>> Restart Nginx"
sudo systemctl enable nginx
sudo systemctl restart nginx

# ====== switch-php (CLI) helper ======
echo ">>> Create /usr/local/bin/switch-php (CLI)"
sudo tee /usr/local/bin/switch-php >/dev/null <<'BASH'
#!/usr/bin/env bash
set -e
if [ -z "${1:-}" ]; then
  echo "Usage: switch-php <8.0|8.1|8.2|8.3|8.4>"
  exit 1
fi
VER="$1"
if [ ! -x "/usr/bin/php${VER}" ]; then
  echo "php${VER} not found. Install it first."
  exit 1
fi
# find priority dynamically: 80 + minor
MINOR="${VER#8.}"
PRIORITY=$((80 + MINOR))
sudo update-alternatives --install /usr/bin/php php "/usr/bin/php${VER}" "${PRIORITY}"
sudo update-alternatives --set php "/usr/bin/php${VER}"
php -v
BASH
sudo chmod +x /usr/local/bin/switch-php

# ====== switch-php-web (Nginx) helper ======
echo ">>> Create /usr/local/bin/switch-php-web (Nginx PHP-FPM)"
sudo tee /usr/local/bin/switch-php-web >/dev/null <<'BASH'
#!/usr/bin/env bash
set -e
if [ -z "${1:-}" ]; then
  echo "Usage: switch-php-web <8.0|8.1|8.2|8.3|8.4> [site_path]"
  echo "Default site_path: /etc/nginx/sites-available/app.conf"
  exit 1
fi
VER="$1"
SITE="${2:-/etc/nginx/sites-available/app.conf}"
SOCK="/run/php/php${VER}-fpm.sock"

if [ ! -S "$SOCK" ]; then
  echo "FPM socket $SOCK not found. Make sure php${VER}-fpm is installed & running."
  exit 1
fi

if [ ! -f "$SITE" ]; then
  echo "Nginx site config not found: $SITE"
  exit 1
fi

sudo sed -i -E "s|fastcgi_pass unix:/run/php/php[0-9]\.[0-9]-fpm\.sock;|fastcgi_pass unix:${SOCK};|g" "$SITE"
sudo systemctl reload php${VER}-fpm || true
sudo nginx -t
sudo systemctl reload nginx
echo "Switched Nginx to PHP-FPM ${VER} (${SOCK})"
BASH
sudo chmod +x /usr/local/bin/switch-php-web

echo ">>> All done!"
echo "CLI switch:   switch-php 8.4"
echo "Nginx switch: switch-php-web 8.4  # lalu cek: curl -I http://localhost"
