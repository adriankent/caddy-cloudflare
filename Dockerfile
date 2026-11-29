# Caddy with Cloudflare DNS and Layer 4 TCP proxying.
#
# Stock caddy cannot do DNS-01 with Cloudflare — the DNS provider modules are
# not compiled into the official image. A Caddyfile containing `acme_dns
# cloudflare` fails to *adapt* without this module, which surfaces as an
# unrecognised-module error rather than anything resembling a TLS problem.
#
# DNS-01 is what you need when a hostname cannot answer an HTTP-01 challenge:
# internal-only names, split-horizon DNS, wildcards, or no inbound port 80.
#
# Built in CI and pushed to GHCR, deliberately NOT at deploy time. Building a
# reverse proxy as part of deploying it means a broken build takes down every
# service behind it, and it fails at the worst possible moment — after the old
# containers are already gone.
#
# CADDY_VERSION pins the Caddy binary and the builder/runtime images. Bumping it publishes a new image; it does
# not move anything already running. Rolling out is a separate step: change the
# pinned tag in your compose file, which forces a real container recreate rather
# than a restart. That distinction matters — a restart keeps the container's
# original environment, so an image whose internal paths moved can break while
# apparently running the correct image ID.
ARG CADDY_VERSION=2.11.7

FROM caddy:${CADDY_VERSION}-builder-alpine AS builder

ARG CADDY_VERSION
RUN GOTOOLCHAIN=auto xcaddy build "v${CADDY_VERSION}" \
    --with github.com/caddy-dns/cloudflare \
    --with github.com/mholt/caddy-l4@v0.1.3

FROM caddy:${CADDY_VERSION}-alpine

COPY --from=builder /usr/bin/caddy /usr/bin/caddy

ARG CADDY_VERSION
LABEL org.opencontainers.image.source="https://github.com/adriankent/caddy-cloudflare" \
      org.opencontainers.image.title="Caddy with Cloudflare DNS and Layer 4 TCP proxying" \
      org.opencontainers.image.description="Caddy ${CADDY_VERSION} built with the caddy-dns/cloudflare and mholt/caddy-l4 modules, for forwarding TCP and issuing certificates over the ACME DNS-01 challenge. Use this when your hostnames cannot answer an HTTP-01 challenge -- internal-only names, split-horizon DNS, or anything not publicly resolvable. Stock caddy cannot do this: without the module, a Caddyfile containing 'acme_dns cloudflare' or 'dns cloudflare' fails to adapt at startup. This image is otherwise unmodified upstream Caddy on Alpine, same entrypoint and same layout, with no config baked in. USAGE: mount your Caddyfile at /etc/caddy/Caddyfile and set CLOUDFLARE_API_TOKEN (a Cloudflare API token with Zone:DNS:Edit on the relevant zones) plus CLOUDFLARE_EMAIL. Persist /data (certificates and ACME account keys -- losing it forces re-issuance and can hit rate limits) and /config. Ports 80 and 443. Tags are exact Caddy versions and there is deliberately no 'latest', so a redeploy cannot silently change your reverse proxy. Built by GitHub Actions from a pinned Dockerfile; the only build input is CADDY_VERSION." \
      org.opencontainers.image.licenses="Apache-2.0" \
      org.opencontainers.image.url="https://caddyserver.com" \
      org.opencontainers.image.documentation="https://github.com/caddy-dns/cloudflare" \
      org.opencontainers.image.base.name="docker.io/library/caddy:${CADDY_VERSION}-alpine" \
      org.opencontainers.image.version="${CADDY_VERSION}" \
      org.opencontainers.image.vendor="adriankent"

# Read the config from the bind-mounted Caddyfile and stay in the foreground.
CMD ["caddy", "run", "--config", "/etc/caddy/Caddyfile", "--adapter", "caddyfile"]
