#!/bin/sh
set -e

echo "==> Starting entrypoint script..."

# ── 1. Create .env from environment variables ─────────────────────────────────
echo "==> Creating .env file..."
cat > /var/www/html/.env << EOF
APP_NAME=${APP_NAME:-ContactLensApp}
APP_ENV=${APP_ENV:-production}
APP_KEY=${APP_KEY:-}
APP_DEBUG=${APP_DEBUG:-false}
APP_URL=${APP_URL:-http://localhost}

LOG_CHANNEL=stack
LOG_STACK=single
LOG_LEVEL=${LOG_LEVEL:-error}

DB_CONNECTION=${DB_CONNECTION:-mysql}
DB_HOST=${DB_HOST:-127.0.0.1}
DB_PORT=${DB_PORT:-3306}
DB_DATABASE=${DB_DATABASE:-railway}
DB_USERNAME=${DB_USERNAME:-root}
DB_PASSWORD=${DB_PASSWORD:-}

SESSION_DRIVER=${SESSION_DRIVER:-database}
SESSION_LIFETIME=120
SESSION_PATH=/
SESSION_DOMAIN=null

BROADCAST_CONNECTION=log
FILESYSTEM_DISK=local
QUEUE_CONNECTION=${QUEUE_CONNECTION:-database}

CACHE_STORE=${CACHE_STORE:-database}
CACHE_PREFIX=

MAIL_MAILER=${MAIL_MAILER:-log}
MAIL_HOST=${MAIL_HOST:-127.0.0.1}
MAIL_PORT=${MAIL_PORT:-2525}
MAIL_USERNAME=${MAIL_USERNAME:-null}
MAIL_PASSWORD=${MAIL_PASSWORD:-null}
MAIL_ENCRYPTION=${MAIL_ENCRYPTION:-null}
MAIL_FROM_ADDRESS=${MAIL_FROM_ADDRESS:-hello@example.com}
MAIL_FROM_NAME=${APP_NAME:-ContactLensApp}
EOF
echo "==> .env file created."

# ── 2. Generate app key if not set ────────────────────────────────────────────
if [ -z "$APP_KEY" ]; then
    echo "==> Generating APP_KEY..."
    php artisan key:generate --force
fi

# ── 3. Wait for MySQL ─────────────────────────────────────────────────────────
if [ "$DB_CONNECTION" = "mysql" ]; then
    echo "==> Waiting for MySQL at ${DB_HOST}:${DB_PORT}..."
    for i in $(seq 1 30); do
        php -r "new PDO('mysql:host=${DB_HOST};port=${DB_PORT};dbname=${DB_DATABASE}', '${DB_USERNAME}', '${DB_PASSWORD}');" \
            2>/dev/null && echo "==> MySQL is ready!" && break
        echo "    Attempt $i/30 — retrying in 2s..."
        sleep 2
    done
fi

# ── 4. Run migrations ─────────────────────────────────────────────────────────
echo "==> Running migrations..."
php artisan migrate --force

# ── 5. Cache config & views ───────────────────────────────────────────────────
echo "==> Caching config & views..."
php artisan config:cache
# route:cache disabled — duplicate routes in api.php
php artisan view:cache

# ── 6. Storage link ───────────────────────────────────────────────────────────
echo "==> Linking storage..."
php artisan storage:link --force 2>/dev/null || true

# ── 7. Fix permissions ────────────────────────────────────────────────────────
echo "==> Fixing permissions..."
chown -R www-data:www-data /var/www/html/storage /var/www/html/bootstrap/cache
chmod -R 775 /var/www/html/storage /var/www/html/bootstrap/cache

# ── 8. Set nginx port (Railway uses $PORT env var) ────────────────────────────
NGINX_PORT=${PORT:-80}
echo "==> Nginx will listen on port ${NGINX_PORT}..."
sed -i "s/\${NGINX_PORT:-80}/${NGINX_PORT}/" /etc/nginx/conf.d/default.conf

# ── 9. Start php-fpm in background ───────────────────────────────────────────
echo "==> Starting php-fpm..."
php-fpm -D

# ── 10. Start Nginx in foreground ─────────────────────────────────────────────
echo "==> Starting Nginx..."
exec nginx -g "daemon off;"