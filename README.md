# caddy-cloudflare

[Caddy](https://caddyserver.com) built with the
[caddy-dns/cloudflare](https://github.com/caddy-dns/cloudflare) module, so it can
issue certificates over the ACME **DNS-01** challenge.

```
ghcr.io/adriankent/caddy-cloudflare:2.11.4
```

## Why this exists

Stock `caddy` cannot do DNS-01 with Cloudflare. The DNS provider modules are not
compiled into the official image, so a Caddyfile containing `acme_dns cloudflare`
or a `tls` block with `dns cloudflare` **fails to adapt at startup** — the error
is an unrecognised module, not a TLS failure, which is a confusing way to find out.

You need DNS-01 when your hostnames cannot answer an HTTP-01 challenge:

- internal-only names that do not resolve on the public internet
- split-horizon DNS, where a name resolves differently inside and outside
- wildcard certificates, which HTTP-01 cannot issue at all
- hosts with no inbound port 80

The image is otherwise **unmodified upstream Caddy on Alpine** — same entrypoint,
same filesystem layout, same defaults. Only the binary is swapped for one built
with the extra module. No configuration is baked in.

## Usage

```yaml
services:
  caddy:
    image: ghcr.io/adriankent/caddy-cloudflare:2.11.4
    restart: always
    ports:
      - "80:80"
      - "443:443"
    environment:
      CLOUDFLARE_API_TOKEN: "${CLOUDFLARE_API_TOKEN}"
      CLOUDFLARE_EMAIL: "${CLOUDFLARE_EMAIL}"
    volumes:
      - ./Caddyfile:/etc/caddy/Caddyfile:ro
      - caddy_data:/data
      - caddy_config:/config

volumes:
  caddy_data:
  caddy_config:
```

A minimal Caddyfile using DNS-01 for every site:

```caddyfile
{
    email {env.CLOUDFLARE_EMAIL}
    acme_dns cloudflare {env.CLOUDFLARE_API_TOKEN} {
        resolvers 1.1.1.1 1.0.0.1
    }
}

internal.example.com {
    reverse_proxy some-service:8080
}
```

### The Cloudflare API token

Create it at **My Profile → API Tokens → Create Token**. It needs:

| Permission | Scope |
|---|---|
| `Zone:DNS:Edit` | the zones you issue certificates for |
| `Zone:Zone:Read` | the same zones |

Use a scoped API **token**, not a Global API Key. The Global Key has full account
access and this container does not need it.

### Persist `/data`

`/data` holds your certificates **and your ACME account key**. Losing it means
every certificate is re-issued from scratch on next start. Let's Encrypt applies
[rate limits](https://letsencrypt.org/docs/rate-limits/) that are easy to hit if
this happens repeatedly — a container that restarts often with an ephemeral
`/data` can lock itself out for a week.

### Slow first issuance is normal

DNS-01 waits for the challenge record to propagate. The first certificate for a
zone can take a couple of minutes. If it consistently times out, set an explicit
resolver (as above) so Caddy does not depend on the container's DNS, which may
return a cached negative answer.

## Tags

Tags are **exact Caddy versions** — `2.11.4`, and so on.

There is deliberately **no `latest` tag**. A floating tag on a reverse proxy means
an unrelated redeploy can silently change the thing that fronts every service you
run. Pin a version, and move it when you mean to.

Note that pulling a new image is not enough on its own: a container **restart**
keeps its original environment and entrypoint, so an image whose internals moved
can break while apparently running the correct image ID. Change the tag and let
your orchestrator **recreate** the container.

## Build

One build argument:

| Arg | Default | Meaning |
|---|---|---|
| `CADDY_VERSION` | `2.11.4` | Used for both the builder and runtime base images |

```bash
docker build --build-arg CADDY_VERSION=2.11.4 -t caddy-cloudflare:2.11.4 .
```

Images are built by GitHub Actions on push, on manual dispatch, and weekly
against upstream Caddy releases. The weekly run builds an image for any new
version and does nothing when the tag already exists.

Published images are **`linux/amd64` only**. The Dockerfile itself is
arch-agnostic and builds fine on arm64 natively — but cross-building it in CI
means compiling Caddy under emulation, which is slow enough not to be worth it
here. Build locally if you need arm64.

## Verifying the module is present

```bash
docker run --rm ghcr.io/adriankent/caddy-cloudflare:2.11.4 caddy list-modules | grep cloudflare
```

Expected: `dns.providers.cloudflare`.

To check a config before deploying it — this catches a missing module immediately,
and needs no credentials:

```bash
docker run --rm -v ./Caddyfile:/etc/caddy/Caddyfile:ro \
  ghcr.io/adriankent/caddy-cloudflare:2.11.4 \
  caddy adapt --config /etc/caddy/Caddyfile --adapter caddyfile
```

## Licensing

Caddy is [Apache-2.0](https://github.com/caddyserver/caddy/blob/master/LICENSE).
The caddy-dns/cloudflare module is
[MIT](https://github.com/caddy-dns/cloudflare/blob/master/LICENSE). The build
recipe in this repository is MIT — see [LICENSE](LICENSE).

This is an unofficial community build and is not affiliated with or endorsed by
Caddy or Cloudflare.
