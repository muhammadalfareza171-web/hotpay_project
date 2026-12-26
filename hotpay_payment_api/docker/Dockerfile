FROM php:8.3-fpm-alpine

# Install system dependencies & PHP extensions required by Laravel 13
RUN apk add --no-cache \
        bash \
        curl \
        git \
        unzip \
        icu-dev \
        oniguruma-dev \
        libzip-dev \
        libpq-dev \
        sqlite-dev \
    && docker-php-ext-install -j$(nproc) \
        pdo_mysql \
        pdo_pgsql \
        pdo_sqlite \
        mbstring \
        bcmath \
        intl \
        zip \
        opcache \
    && rm -rf /var/cache/apk/*

# Install Composer from official image
COPY --from=composer:2 /usr/bin/composer /usr/bin/composer

WORKDIR /var/www/html

# Copy application files
COPY . /var/www/html

# Install PHP dependencies (production-ready, no dev packages)
RUN composer install \
        --no-interaction \
        --prefer-dist \
        --optimize-autoloader \
        --no-dev \
        --no-scripts \
    && php artisan package:discover --ansi || true

# Copy entrypoint script & make executable (strip CRLF just in case)
COPY docker/entrypoint.sh /usr/local/bin/entrypoint.sh
RUN sed -i 's/\r$//' /usr/local/bin/entrypoint.sh \
    && chmod +x /usr/local/bin/entrypoint.sh \
    && mkdir -p storage/app/private storage/app/public storage/framework/cache/data storage/framework/sessions storage/framework/testing storage/framework/views storage/logs bootstrap/cache \
    && chown -R www-data:www-data storage bootstrap/cache

EXPOSE 9000

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
