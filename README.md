# Multi‑PHP Setup on Ubuntu (Nginx + PHP‑FPM + MySQL 8.4)

The `multi-php.sh` script installs multiple PHP versions at once (8.0–8.4), sets up Nginx + PHP‑FPM, installs MySQL 8.4 LTS, and creates helpers to quickly switch PHP versions (CLI and Nginx). Suitable for Laravel/modern PHP workflows on development machines or staging servers.

> Note: The script will create/overwrite Nginx configuration at the default paths listed below and will restart related services. Run at your own discretion.

## What It Installs
- PHP 8.0, 8.1, 8.2, 8.3, 8.4 with common extensions: `mysql`, `xml`, `curl`, `mbstring`, `zip`, `gd`, `intl`, `bcmath`, `soap`.
- Nginx with a simple vhost configuration that is Laravel‑friendly.
- MySQL Server 8.4 LTS (via Oracle APT repo).
- Helpers:
  - `switch-php` to switch PHP CLI via `update-alternatives`.
  - `switch-php-web` to switch the PHP‑FPM socket in Nginx config.

## Prerequisites
- Ubuntu 22.04/24.04 (recommended) with `sudo` access and internet connectivity.
- Port 80 not used by other services (or be ready to adjust the port/Nginx).

## Quick Start
1. Optional: adjust the variables in the CONFIG section in `multi-php.sh` (see the “Configurable Variables” section).
2. Run the script:
   ```bash
   chmod +x multi-php.sh
   ./multi-php.sh
   ```
3. After completion:
   - Switch PHP CLI version:
     ```bash
     switch-php 8.4
     php -v
     ```
   - Switch PHP‑FPM version in Nginx (socket):
     ```bash
     switch-php-web 8.4
     sudo nginx -t && sudo systemctl reload nginx
     ```
   - Check HTTP:
     ```bash
     curl -I http://localhost
     ```

## Configurable Variables (at the top of the script)
- `PHP_VERSIONS` — list of versions to install. Default: `8.0 8.1 8.2 8.3 8.4`.
- `EXTENSIONS` — list of common extensions installed for each PHP version.
- `APP_ROOT` — project/web root path. Default: `/var/www/app` (creates `public/index.php` if missing).
- `SERVER_NAME` — `server_name` value for Nginx. Default: `_` (catch‑all). Change to your domain, e.g., `example.com`.
- `NGINX_SITE` — path to the generated Nginx site file. Default: `/etc/nginx/sites-available/app.conf`.
- `NGINX_SITE_LINK` — symlink path to `sites-enabled`. Default: `/etc/nginx/sites-enabled/app.conf`.

> Note: The initial Nginx config points to the PHP‑FPM 8.3 socket. Use `switch-php-web <version>` to change it to the desired version.

## What the Script Does
- Adds the Ondřej PPA for PHP and updates APT packages.
- Installs each PHP version along with PHP‑FPM and common extensions.
- Registers all PHP CLI versions with `update-alternatives` for easy switching.
- Installs Nginx, creates the app root (if missing), and sets basic permissions (`$USER:www-data` with 775/664).
- Generates the Nginx site file and creates a symlink to `sites-enabled`.
- Installs MySQL 8.4 LTS, enables and starts its service.
- Enables and starts all PHP‑FPM services, and restarts Nginx.
- Creates the `switch-php` (CLI) and `switch-php-web` (Nginx PHP‑FPM) helpers.

## Helper Commands
- `switch-php <8.0|8.1|8.2|8.3|8.4>`
  - Sets `php` (CLI) to point to the selected version using `update-alternatives`.
  - Example:
    ```bash
    switch-php 8.2
    php -v
    ```

* `switch-php-web <8.0|8.1|8.2|8.3|8.4> [site_path]`
  - Replaces the `fastcgi_pass` line in an Nginx config to use the selected FPM socket.
  - Default `site_path`: `/etc/nginx/sites-available/app.conf`.
  - Example:
    ```bash
    switch-php-web 8.1                      # change socket to php8.1-fpm
    switch-php-web 8.4 /path/to/site.conf   # change in a specific site file
    sudo nginx -t && sudo systemctl reload nginx
    ```

## Verification
- PHP CLI:
  ```bash
  php -v
  ```
- PHP‑FPM/Nginx:
  ```bash
  sudo nginx -t
  systemctl status nginx
  curl -I http://localhost
  ```
- MySQL:
  ```bash
  systemctl status mysql
  mysql --version
  ```

## Files & Services Created/Modified
- Nginx:
  - Vhost config: `/etc/nginx/sites-available/app.conf`
  - Symlink: `/etc/nginx/sites-enabled/app.conf`
- Web root:
  - `APP_ROOT/public/index.php` (initial phpinfo if not present)
- Helpers:
  - `/usr/local/bin/switch-php`
  - `/usr/local/bin/switch-php-web`
- Services:
  - `php*-fpm` enabled & started
  - `nginx` enabled & restarted
  - `mysql` enabled & started

## Troubleshooting
- Ondřej PPA failed to add or APT errors:
  - Ensure `software-properties-common` is installed (the script installs it automatically) and try `sudo apt update` again.
- FPM socket not found when running `switch-php-web`:
  - Ensure the `php<version>-fpm` service is active: `systemctl status php8.2-fpm`.
- `nginx -t` error after switching versions:
  - Run `switch-php-web <another-version>`, then `sudo nginx -t` and `sudo systemctl reload nginx`.
- Port 80 in use:
  - Stop other services (e.g., Apache) or change the Nginx port.

## Security & Production Notes
- Web root permissions are set to `$USER:www-data` (775/664). Adjust for production needs (usually stricter with controlled CI/CD).
- For public domains, set an appropriate `server_name` and add TLS (e.g., Certbot/Let’s Encrypt).
- MySQL APT repository URLs may change over time—adjust if needed.

## License
This project is licensed under the MIT License. See `LICENSE` for details.
