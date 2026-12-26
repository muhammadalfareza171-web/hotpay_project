#!/bin/sh
set -e

cd /var/www/html

# Ensure writable runtime directories
mkdir -p \
    storage/app/private \
    storage/app/public \
    storage/framework/cache/data \
    storage/framework/sessions \
    storage/framework/testing \
    storage/framework/views \
    storage/logs \
    bootstrap/cache
chown -R www-data:www-data storage bootstrap/cache

ROLE="${CONTAINER_ROLE:-app}"

# Wait until database connection is ready (works for mysql, pgsql, sqlite)
if [ "${DB_CONNECTION:-mysql}" != "sqlite" ]; then
    echo "[entrypoint] Menunggu koneksi database (${DB_CONNECTION:-mysql} -> ${DB_HOST:-db}:${DB_PORT:-3306})..."
    MAX_TRIES=30
    TRY=0
    until php -r '
        $driver = getenv("DB_CONNECTION") ?: "mysql";
        $host = getenv("DB_HOST") ?: "db";
        $port = getenv("DB_PORT") ?: ($driver === "pgsql" ? "5432" : "3306");
        $db = getenv("DB_DATABASE") ?: "hotpay_payment";
        $user = getenv("DB_USERNAME") ?: "root";
        $pass = getenv("DB_PASSWORD") ?: "";
        try {
            new PDO("{$driver}:host={$host};port={$port};dbname={$db}", $user, $pass, [PDO::ATTR_TIMEOUT => 3]);
            exit(0);
        } catch (Throwable $e) {
            exit(1);
        }
    ' 2>/dev/null; do
        TRY=$((TRY + 1))
        if [ "$TRY" -ge "$MAX_TRIES" ]; then
            echo "[entrypoint] Gagal terhubung ke database setelah ${MAX_TRIES} percobaan."
            exit 1
        fi
        sleep 2
    done
    echo "[entrypoint] Database siap."
fi

# Refresh package discovery cache cleanly
php artisan package:discover --ansi >/dev/null 2>&1 || true

if [ "$ROLE" = "scheduler" ]; then
    echo "[entrypoint] Menjalankan scheduler auto-expire pembayaran..."
    exec php artisan schedule:work
fi

# App role: run migrations & optional idempotent seed
echo "[entrypoint] Menjalankan migrasi database..."
php artisan migrate --force

if [ "${AUTO_SEED:-false}" = "true" ]; then
    echo "[entrypoint] Menjalankan DatabaseSeeder (idempoten)..."
    php artisan db:seed --force
fi

# Re-ensure permissions after artisan commands run as root
chown -R www-data:www-data storage bootstrap/cache

echo "[entrypoint] HotPay Payment API siap dijalankan (php-fpm)."
exec php-fpm
