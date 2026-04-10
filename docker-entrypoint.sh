#!/bin/sh
set -e

echo "==> Starting entrypoint script..."

# ── 1. Generate app key if not set ──────────────────────────────────────────
if [ -z "$APP_KEY" ]; then
    echo "==> Generating APP_KEY..."
    php artisan key:generate --force
fi

# ── 2. Wait for MySQL to be ready ────────────────────────────────────────────
if [ "$DB_CONNECTION" = "mysql" ]; then
    echo "==> Waiting for MySQL at $DB_HOST:$DB_PORT..."
    for i in $(seq 1 30); do
        php -r "new PDO('mysql:host=$DB_HOST;port=$DB_PORT;dbname=$DB_DATABASE', '$DB_USERNAME', '$DB_PASSWORD');" \
            2>/dev/null && echo "==> MySQL is ready!" && break
        echo "    Attempt $i/30 — retrying in 2s..."
        sleep 2
    done
fi

# ── 3. Run migrations ────────────────────────────────────────────────────────
echo "==> Running migrations..."
php artisan migrate --force

# ── 4. Cache config & routes for production ──────────────────────────────────
echo "==> Caching config & routes..."
php artisan config:cache
php artisan route:cache
php artisan view:cache

# ── 5. Storage link ──────────────────────────────────────────────────────────
echo "==> Linking storage..."
php artisan storage:link --force 2>/dev/null || true

# ── 6. Fix permissions ───────────────────────────────────────────────────────
echo "==> Fixing permissions..."
chown -R www-data:www-data /var/www/html/storage /var/www/html/bootstrap/cache
chmod -R 775 /var/www/html/storage /var/www/html/bootstrap/cache

# ── 7. Start php-fpm in background ───────────────────────────────────────────
echo "==> Starting php-fpm..."
php-fpm -D

# ── 8. Start Nginx in foreground (keeps container alive) ─────────────────────
echo "==> Starting Nginx..."
exec nginx -g "daemon off;"