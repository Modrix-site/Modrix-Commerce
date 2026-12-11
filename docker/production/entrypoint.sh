#!/bin/sh
# Prepares the store on every start, then runs the container's command (supervisord).
#
# Required: APP_KEY, DB_CONNECTION, DB_HOST, DB_PORT, DB_DATABASE, DB_USERNAME, DB_PASSWORD.
# First start only: ADMIN_EMAIL and ADMIN_PASSWORD (12+ characters) create the owner;
# ADMIN_NAME, STORE_NAME and STORE_CURRENCY are optional. Without ADMIN_EMAIL, finish the
# install in the browser at /install.
set -eu

cd /var/www/html

as_app() {
    su-exec www-data "$@"
}

if [ -z "${APP_KEY:-}" ]; then
    echo 'APP_KEY is not set. Generate one with: php artisan key:generate --show' >&2
    exit 1
fi

# A new storage volume starts empty or as a copy of the image's folders; make sure every
# folder Laravel writes to is there and belongs to the PHP user.
mkdir -p storage/app/public storage/app/private storage/app/packages \
    storage/framework/cache/data storage/framework/sessions storage/framework/views \
    storage/logs bootstrap/cache
chown -R www-data:www-data storage bootstrap/cache

# The database may still be starting: retry for up to about three minutes.
attempt=1
until as_app php artisan migrate --force --no-interaction; do
    if [ "$attempt" -ge 36 ]; then
        echo 'The database migrations did not run. Check the DB_* settings and that the database is up.' >&2
        exit 1
    fi
    echo "Waiting for the database (try $attempt)..." >&2
    sleep 5
    attempt=$((attempt + 1))
done

lock_file="${ECOMODULAR_INSTALL_LOCK:-storage/app/installed}"
if [ ! -f "$lock_file" ] && [ -n "${ADMIN_EMAIL:-}" ]; then
    # The password goes through the environment, never on the command line.
    if ECOMODULAR_OWNER_PASSWORD="${ADMIN_PASSWORD:-}" as_app php artisan ecomodular:install --no-interaction \
        --store-name="${STORE_NAME:-My Store}" \
        --name="${ADMIN_NAME:-Store Owner}" \
        --email="$ADMIN_EMAIL" \
        --currency="${STORE_CURRENCY:-USD}"; then
        echo "Store installed. Sign in at ${APP_URL:-this site}/login as $ADMIN_EMAIL." >&2
    else
        echo 'The automatic install did not finish (see above). Finish it in the browser at /install.' >&2
    fi
fi

as_app php artisan storage:link --force --no-interaction >/dev/null
as_app php artisan optimize --no-interaction

exec "$@"
