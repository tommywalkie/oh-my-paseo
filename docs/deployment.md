# Deployment

[← Back to the README](../README.md) · [Français](deployment.fr.md)

How to run the stack, connect devices to it, and keep it safe.

## The stack

Two services share an internal network:

- **`paseo`**: the daemon and its agents, built from this image.
- **`paseo-relay`**: the relay that devices meet the daemon on. It is the only service exposed, through Traefik, over TLS.

The daemon connects **outbound** to the relay on the internal network. Clients reach the relay through your public hostname. No port has to be opened on the daemon itself.

## Configuration

Copy `.env.example` to `.env` and fill it in:

| ⚠ Variable | Purpose |
|---|---|
| `PASEO_PASSWORD` | Password the daemon requires from every client |
| `DATA_DIR` | Host folder that holds the `home`, `stores` and `workspace` volumes |
| `RELAY_HOST` | Public hostname of the relay (needs a DNS record pointing at your server) |
| `CERT_RESOLVER` | Name of your Traefik certificate resolver |
| `GHCR_OWNER` | Account or organisation that publishes the image |

```bash
docker compose up -d --build
```

## Pairing a phone or a tablet

```bash
docker exec -it --user paseo paseo paseo daemon pair
```

The command prints a QR code and a pairing link. Scan the code from the Paseo app, or paste the link into it. Pairing is end-to-end encrypted: the relay forwards traffic but cannot read it.

Treat the pairing link like a password.

## Adding more hosts (NAS, PC, other servers)

Each machine runs **its own daemon** and points it at your public relay, then pairs separately. In the environment of that daemon:

```yaml
PASEO_RELAY_ENABLED: "true"
PASEO_RELAY_ENDPOINT: "<RELAY_HOST>:443"   # ⚠ REPLACE with your relay hostname
PASEO_RELAY_USE_TLS: "true"
```

Your client app then lists every paired host, so one phone can drive all of them.

## Security

- **`PASEO_PASSWORD` is mandatory.** The daemon enforces it, and clients send it inside the encrypted channel, so the relay never sees it.
- **The relay does not authenticate anyone.** Anybody who knows `RELAY_HOST` can plug their own daemon into it. They cannot read or control yours, but they use your bandwidth and memory. For personal use, an uncommon hostname is enough.
- **No basic auth on the relay's Traefik router.** The Paseo clients could no longer connect.
- **TLS only on the public side**: the relay is advertised with `PASEO_RELAY_PUBLIC_USE_TLS=true`.
- **Mounts define what agents can touch.** Keep `/workspace` limited to the projects they should work on.

## Updating

1. Pick the new image tag from the [CI](build-and-ci.md#tags-and-versions), for example `sha-<short-commit>`.
2. Set it in the compose file and redeploy.
3. Volumes are untouched: configs, caches and workspaces stay in place.

For production, pin the relay by digest as well (⚠ REPLACE `<digest>`):

```yaml
image: ghcr.io/getpaseo/paseo-relay@sha256:<digest>
```
