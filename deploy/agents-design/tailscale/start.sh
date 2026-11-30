#!/bin/sh
# Writes the Serve config for the Tailscale Service, then starts Tailscale's own
# container entrypoint. The config names the Service's full DNS name, which holds the
# tailnet name, so it is built from BETTER_AUTH_URL (.env) rather than committed.
set -eu
host="${BETTER_AUTH_URL#https://}"
host="${host%%/*}"
case "$host" in
  agent-designs.*.ts.net) ;;
  *) echo "BETTER_AUTH_URL must be https://agent-designs.<tailnet>.ts.net (got: $BETTER_AUTH_URL)" >&2; exit 1 ;;
esac
mkdir -p /run/serve
cat > /run/serve/serve.json <<JSON
{
  "Services": {
    "svc:agent-designs": {
      "TCP": { "443": { "HTTPS": true } },
      "Web": {
        "$host:443": { "Handlers": { "/": { "Proxy": "http://127.0.0.1:4400" } } }
      }
    }
  }
}
JSON
exec /usr/local/bin/containerboot
