# syntax=docker/dockerfile:1

FROM dunglas/frankenphp:static-builder-musl AS builder

ARG FRANKENPHP_VERSION
ENV FRANKENPHP_VERSION=${FRANKENPHP_VERSION}

ADD --keep-git-dir=true https://github.com/php/frankenphp.git#${FRANKENPHP_VERSION} /go/src/app/

RUN --mount=type=secret,id=github-token \
    default_extensions="$(sed -n 's/^defaultExtensions="\([^"]*\)".*/\1/p' build-static.sh)" && \
    case ",${default_extensions}," in \
        *,xhprof,*) extensions="${default_extensions}" ;; \
        *) extensions="${default_extensions},xhprof" ;; \
    esac && \
    if [ -s /run/secrets/github-token ]; then GITHUB_TOKEN="$(cat /run/secrets/github-token)" && export GITHUB_TOKEN; fi && \
    PHP_EXTENSIONS="${extensions}" ./build-static.sh || { \
        status=$?; \
        for log in dist/log/spc.shell.log dist/log/lib.*.cmake-configure.log; do \
            if [ -f "$log" ]; then \
                printf '\n--- %s ---\n' "$log"; \
                cat "$log" || true; \
            fi; \
        done; \
        exit "$status"; \
    } && \
    printf '%s\n' "<?php exit([__FILE__, 'probe'] === \$_SERVER['argv'] ? 0 : 1);" > /tmp/frankenphp-argv.php && \
    "dist/frankenphp-linux-$(uname -m)" php-cli /tmp/frankenphp-argv.php probe && \
    rm /tmp/frankenphp-argv.php

FROM scratch

LABEL org.opencontainers.image.title="WatchState FrankenPHP"
LABEL org.opencontainers.image.description="Static FrankenPHP with the PHP extensions required by WatchState"
LABEL org.opencontainers.image.source="https://github.com/arabcoders/franken_builder"

COPY --from=builder /go/src/app/dist/frankenphp-linux-* /usr/local/bin/frankenphp

ENTRYPOINT ["/usr/local/bin/frankenphp"]
