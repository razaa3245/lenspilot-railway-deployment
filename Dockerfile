# ── Stage 1: Build front-end assets ─────────────────────────────────────────
FROM node:18-bullseye AS node-builder
WORKDIR /var/www/html
COPY package.json package-lock.json* ./
RUN npm ci --silent || npm install --silent
COPY resources/ resources/
COPY vite.config.js .
RUN npm run build --silent || true

# ── Stage 2: PHP + Nginx (single container for Railway) ──────────────────────
FROM php:8.2-fpm-bullseye

WORKDIR /var/www/html

# ── System dependencies ───────────────────────────────────────────────────────
RUN apt-get update && apt-get install -y \
    nginx \
    git \
    curl \
    zip \
    unzip \
    libpng-dev \
    libjpeg62-turbo-dev \
    libfreetype6-dev \
    libonig-dev \
    libxml2-dev \
    libzip-dev \
    && rm -rf /var/lib/apt/lists/*

# ── PHP extensions ────────────────────────────────────────────────────────────
RUN docker-php-ext-configure gd --with-freetype --with-jpeg \
    && docker-php-ext-install -j$(nproc) \
        pdo \
        pdo_mysql \
        mbstring \
        exif \
        pcntl \
        bcmath \
        gd \
        zip \
        xml

# ── Composer ──────────────────────────────────────────────────────────────────
COPY --from=composer:2 /usr/bin/composer /usr/bin/composer

# ── PHP dependencies (cached layer) ──────────────────────────────────────────
COPY composer.json composer.lock ./
RUN composer install \
    --no-dev \
    --no-scripts \
    --prefer-dist \
    --no-interaction \
    --no-progress \
    --optimize-autoloader

# ── Copy application source ───────────────────────────────────────────────────
COPY . /var/www/html

# ── Copy built front-end assets from node stage ───────────────────────────────
COPY --from=node-builder /var/www/html/public/build /var/www/html/public/build

# ── Nginx config ──────────────────────────────────────────────────────────────
COPY nginx/default.conf /etc/nginx/conf.d/default.conf
# Remove default nginx site
RUN rm -f /etc/nginx/sites-enabled/default

# ── Entrypoint script ─────────────────────────────────────────────────────────
COPY docker-entrypoint.sh /usr/local/bin/docker-entrypoint.sh
RUN chmod +x /usr/local/bin/docker-entrypoint.sh

# ── Storage & cache dirs ──────────────────────────────────────────────────────
RUN mkdir -p /var/www/html/storage/logs \
             /var/www/html/storage/framework/cache \
             /var/www/html/storage/framework/sessions \
             /var/www/html/storage/framework/views \
             /var/www/html/bootstrap/cache \
    && chown -R www-data:www-data /var/www/html/storage /var/www/html/bootstrap/cache \
    && chmod -R 775 /var/www/html/storage /var/www/html/bootstrap/cache

# Railway uses dynamic PORT env var — default to 80
EXPOSE 80

ENTRYPOINT ["/usr/local/bin/docker-entrypoint.sh"]