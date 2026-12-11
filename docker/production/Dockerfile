# syntax=docker/dockerfile:1
#
# Modrix Commerce production image: Nginx + PHP-FPM + queue worker + scheduler in one
# container, listening on port 8080. Published to ghcr.io/modrix-site/modrix-commerce by
# .github/workflows/docker-image.yml.
#
#   docker build -f docker/production/Dockerfile -t modrix-commerce .
#
# Run it with a MySQL database, APP_KEY and the DB_* variables, and a volume on
# /var/www/html/storage. Set ADMIN_EMAIL and ADMIN_PASSWORD (12+ characters) to create the
# owner on first start; see docker/production/entrypoint.sh for every variable it reads.

FROM php:8.4-fpm-alpine AS base

RUN apk add --no-cache icu-libs libzip libpng libjpeg-turbo freetype nginx supervisor su-exec mysql-client \
    && apk add --no-cache --virtual .build-deps $PHPIZE_DEPS icu-dev libzip-dev libpng-dev libjpeg-turbo-dev freetype-dev \
    && docker-php-ext-configure gd --with-freetype --with-jpeg \
    && docker-php-ext-install -j"$(nproc)" bcmath intl pdo_mysql zip gd opcache pcntl \
    && pecl install redis \
    && docker-php-ext-enable redis \
    && apk del .build-deps \
    && rm -rf /tmp/pear

WORKDIR /var/www/html

# Dependencies and the front-end build. Node is only in this stage. Its output (vendor/ is
# pure PHP, public/build is static files) does not depend on the CPU, so it runs once on the
# builder's own platform: the front-end tools' native binaries crash under ARM emulation.
FROM --platform=$BUILDPLATFORM base AS build

RUN apk add --no-cache nodejs npm git unzip
COPY --from=composer:2 /usr/bin/composer /usr/bin/composer

COPY . .
RUN rm -rf .env node_modules vendor public/build public/hot public/storage \
    && composer install --no-dev --prefer-dist --optimize-autoloader --no-interaction --no-progress \
    && npm ci --no-audit --no-fund \
    && npm run build \
    && rm -rf node_modules tests docs .github tmp output .agents .claude .superpowers \
    && rm -f bootstrap/cache/*.php

FROM base

ENV APP_ENV=production \
    APP_DEBUG=false \
    LOG_CHANNEL=stderr

COPY docker/php/php.ini /usr/local/etc/php/conf.d/zz-ecomodular.ini
COPY docker/production/php.ini /usr/local/etc/php/conf.d/zz-production.ini
COPY docker/production/php-fpm.conf /usr/local/etc/php-fpm.d/zz-modrix.conf
COPY docker/production/nginx.conf /etc/nginx/http.d/default.conf
COPY docker/production/supervisord.conf /etc/supervisord.conf
COPY --chmod=755 docker/production/entrypoint.sh /usr/local/bin/modrix-entrypoint
COPY --from=build --chown=www-data:www-data /var/www/html /var/www/html

RUN mkdir -p /run/nginx

EXPOSE 8080

ENTRYPOINT ["modrix-entrypoint"]
CMD ["supervisord", "-c", "/etc/supervisord.conf"]
