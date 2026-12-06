# syntax=docker/dockerfile:1
ARG PHP_IMAGE=php:8.4-apache-trixie@sha256:95c1a1dfaaffef4bcfee563838c50620457a3c00196c4bf5ddb66934d707fea2
ARG NODE_IMAGE=node:22-bookworm-slim
ARG COMPOSER_IMAGE=composer:2

FROM scratch AS source
# Buildx supplies the named source context.
# hadolint ignore=DL3022
COPY --from=syspass / /

FROM ${NODE_IMAGE} AS assets
WORKDIR /src
COPY --from=source / ./
RUN npm ci --no-audit --no-fund && npm run build \
    && test -s public/js/app-main.min.js \
    && mkdir /assets \
    && cp -a --parents public app/modules/web/themes /assets/

FROM ${PHP_IMAGE} AS php-runtime
# PHPIZE_DEPS is the official image’s space-separated package list.
# hadolint ignore=SC2086
RUN set -eux; \
    apt-get update; \
    apt-get install -y --no-install-recommends \
        ca-certificates curl locales libfreetype6 libicu76 libjpeg62-turbo libldap2 libpng16-16t64 \
        $PHPIZE_DEPS libfreetype6-dev libicu-dev libjpeg62-turbo-dev libldap2-dev libpng-dev; \
    docker-php-ext-configure gd --with-freetype --with-jpeg; \
    docker-php-ext-configure ldap --with-libdir="lib/$(dpkg-architecture -qDEB_HOST_MULTIARCH)"; \
    docker-php-ext-install -j2 gd gettext intl ldap opcache pdo_mysql; \
    apt-get purge -y --auto-remove $PHPIZE_DEPS libfreetype6-dev libicu-dev libjpeg62-turbo-dev libldap2-dev libpng-dev; \
    rm -rf /var/lib/apt/lists/*; \
    for locale in ca_ES da_DK de_DE en_US es_ES fo_FO fr_FR hu_HU it_IT ja_JP nl_NL pl_PL pt_BR ru_RU; do \
        localedef -i "$locale" -f UTF-8 "$locale.UTF-8"; \
    done; \
    localedef -i da_DK -f UTF-8 da.UTF-8; \
    localedef -i fo_FO -f UTF-8 fo.UTF-8

FROM ${COMPOSER_IMAGE} AS composer-bin
FROM php-runtime AS dependencies
WORKDIR /src
RUN apt-get update && apt-get install -y --no-install-recommends unzip && rm -rf /var/lib/apt/lists/*
COPY --from=composer-bin /usr/bin/composer /usr/local/bin/composer
COPY --from=source / ./
RUN COMPOSER_ALLOW_SUPERUSER=1 composer validate --no-check-publish \
    && COMPOSER_ALLOW_SUPERUSER=1 composer install --no-dev --prefer-dist --no-interaction --no-progress --optimize-autoloader --no-scripts \
    && composer check-platform-reqs --no-dev

FROM php-runtime AS production
ARG UPSTREAM_REVISION
ARG APPLICATION_VERSION
ARG APPLICATION_BUILD
ARG DISTRIBUTION_REVISION
ARG BUILD_CREATED
LABEL org.opencontainers.image.title="sysPass" \
      org.opencontainers.image.version="${APPLICATION_VERSION}" \
      org.opencontainers.image.source="https://github.com/nuxsmin/docker-syspass" \
      org.opencontainers.image.revision="${DISTRIBUTION_REVISION}" \
      org.opencontainers.image.licenses="GPL-3.0-or-later" \
      org.opencontainers.image.documentation="https://github.com/nuxsmin/docker-syspass" \
      org.opencontainers.image.created="${BUILD_CREATED}" \
      org.syspass.upstream.revision="${UPSTREAM_REVISION}" \
      org.syspass.upstream.build="${APPLICATION_BUILD}"
WORKDIR /opt/syspass
COPY --from=source /app/ app/
COPY --from=source /lib/ lib/
COPY --from=source /schemas/ schemas/
COPY --from=source /docs/licenses/ /usr/share/doc/syspass/licenses/
COPY --from=source /index.php /api.php /cli.php /favicon.ico /favicon.svg /COPYING ./
COPY --from=assets /assets/ ./
COPY --from=dependencies /src/vendor/ vendor/
COPY docker/syspass.conf /etc/apache2/sites-available/syspass.conf
COPY docker/php.ini /usr/local/etc/php/conf.d/zz-syspass.ini
COPY --chmod=0755 docker/entrypoint.sh /usr/local/bin/syspass-entrypoint
ENV LANG=en_US.UTF-8 APACHE_RUN_DIR=/tmp/apache APACHE_PID_FILE=/tmp/apache/apache2.pid APACHE_LOCK_DIR=/tmp/apache
# PHP extension probes and sed patterns require literal dollar signs.
# hadolint ignore=SC2016
RUN set -eux; \
    test -n "$UPSTREAM_REVISION"; \
    apt-get purge -y libc6-dev linux-libc-dev libcrypt-dev mount; \
    apt-get update; \
    apt-get upgrade -y; \
    printf '%s\n' 'deb [signed-by=/usr/share/keyrings/debian-archive-keyring.gpg] http://deb.debian.org/debian trixie-backports main' > /etc/apt/sources.list.d/syspass-backports.list; \
    apt-get update; \
    apt-get install -y --no-install-recommends curl/trixie-backports libcurl4t64/trixie-backports; \
    rm -rf /var/lib/apt/lists/*; \
    sed -i 's/^Listen 80$/Listen 8080/' /etc/apache2/ports.conf; \
    a2dissite 000-default; \
    a2disconf other-vhosts-access-log; \
    a2dismod -f status autoindex; \
    a2ensite syspass; \
    cp "$PHP_INI_DIR/php.ini-production" "$PHP_INI_DIR/php.ini"; \
    printf '# Application defaults are supplied by upstream.\n' > .env; \
    chown www-data:www-data app/config app/backup app/cache app/temp; \
    chmod 0750 app/config; \
    chmod 0700 app/backup app/cache app/temp; \
    php -r 'foreach (explode(" ", "pdo pdo_mysql dom gd iconv json gettext fileinfo zlib libxml mbstring ldap intl openssl curl simplexml opcache") as $ext) { if (!extension_loaded($ext === "opcache" ? "Zend OPcache" : $ext)) { fwrite(STDERR, "Missing extension: $ext\n"); exit(1); } }'
USER 33:33
EXPOSE 8080
STOPSIGNAL SIGWINCH
HEALTHCHECK --interval=15s --timeout=5s --start-period=20s --retries=4 \
    CMD ["curl", "--fail", "--silent", "--max-time", "3", "--output", "/dev/null", "http://127.0.0.1:8080/favicon.ico"]
ENTRYPOINT ["syspass-entrypoint"]
CMD ["apache2-foreground"]
