# syntax=docker/dockerfile:1

FROM dunglas/frankenphp:static-builder-musl AS builder

ARG FRANKENPHP_VERSION
ENV FRANKENPHP_VERSION=${FRANKENPHP_VERSION}

ADD --keep-git-dir=true https://github.com/php/frankenphp.git#${FRANKENPHP_VERSION} /go/src/app/

# Work around static-php-cli v3's missing libjpeg -> zlib dependency on Linux.
# Preserve the upstream package definition and add the dependency before resolution.
RUN printf '%s\n' \
        '{"name":"franken-builder","autoload":"spc-libjpeg-zlib.php"}' > spc.registry.json && \
    printf '%s\n' \
        '<?php' \
        '$config = \StaticPHP\Config\PackageConfig::get("libjpeg");' \
        '$config["depends@linux"] = array_values(array_unique([...($config["depends@linux"] ?? $config["depends@unix"] ?? $config["depends"] ?? []), "zlib"]));' \
        '\StaticPHP\Config\PackageConfig::loadFromArray(["libjpeg" => $config], "core");' > spc-libjpeg-zlib.php

ENV SPC_REGISTRIES=/go/src/app/spc.registry.json

RUN --mount=type=secret,id=github-token \
    default_extensions="$(sed -n 's/^extensions: *"\([^"]*\)".*/\1/p' craft.yml)" && \
    if [ -z "${default_extensions}" ]; then printf '%s\n' 'Could not read default extensions from craft.yml' >&2; exit 1; fi && \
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
