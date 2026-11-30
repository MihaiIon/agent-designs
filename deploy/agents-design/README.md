# Agents Design deployment

One Doop server shared by two collaborators and their coding agents, with all state in a
dedicated Supabase project: Postgres for canvases and accounts, Storage (S3-compatible) for
uploaded assets and thumbnails. It is reachable only over the collaborators' tailnet, at a
Tailscale Service name that stays the same whichever machine runs it. The machine running the
server keeps nothing, so the same stack starts on any collaborator's machine.

Full setup, step by step: [`install.md`](../../install.md).
Planning: [`_bmad-output/epic-shared-design-canvas/`](../../_bmad-output/epic-shared-design-canvas/).

## Services

| Service         | Role                                                                                                                      |
| --------------- | ------------------------------------------------------------------------------------------------------------------------- |
| `instance-lock` | Holds a Postgres advisory lock for as long as the stack runs; nothing else starts without it                              |
| `tailscale`     | Joins the tailnet as this machine's tagged node and hosts the Service `svc:agent-designs` (HTTPS on 443, proxied to Doop) |
| `doop`          | The Doop server, inside Tailscale's network namespace                                                                     |

## Why only one server

Doop keeps canvases in process memory, loaded from the database at boot, and its realtime
rooms live in that process. Two servers on one database never see each other's edits and
overwrite them. Many clients (browsers, agents over MCP) share one server instead.

`instance-lock` enforces this. A second stack, anywhere, exits with
`REFUSED: another Agents Design Doop server already holds the instance lock.` and never
advertises the Tailscale Service. Postgres frees the lock when that connection closes (stop,
crash, lost network).

## Run

> **Agents and collaborators: use the deployed instance, do not launch this stack.**
> The shared server is already running and reachable at the Tailscale Service name
> (`BETTER_AUTH_URL` in `.env`, MCP at `<that URL>/mcp`). `docker compose up` below is for
> the designated host machine only — a second stack is refused by `instance-lock` anyway,
> and starting one on a workstation just burns a build. To _use_ Agents Design, connect to
> the Service URL; to _develop_ this repo, use `bun install && bun run dev` (local pglite,
> unrelated to the shared deployment).

Requires Docker, a Supabase project and a tailnet set up as in [`install.md`](../../install.md).
From this folder:

```bash
cp example.env .env   # then fill it in; see the comments in example.env
docker compose up -d --build
docker compose logs -f instance-lock tailscale doop
```

Doop answers at `https://agent-designs.<tailnet>.ts.net` from any device signed in to the
tailnet (each person needs the Tailscale app on their own computer), and at
`http://localhost:4400` on the machine running it. Migrations run at boot.

To move to another machine: `docker compose down` here, then `docker compose up -d` there with
the same `.env` values except `TS_HOSTNAME` (share them through a password manager, never through
git).

## Notes

- `tailscale/start.sh` writes the Serve config at startup from `BETTER_AUTH_URL`: it names the
  Service's full DNS name, which contains the tailnet name and so stays out of git.
- `doop` uses Tailscale's network: when `tailscale` restarts, run
  `docker compose up -d --force-recreate tailscale doop`.
- `S3_FORCE_PATH_STYLE=true` is set by the compose file: Supabase Storage only accepts
  path-style S3 URLs.
- The session pooler gives each client connection its own server connection; the free plan's
  pool is small, and the lock plus Doop's pool fit in it.
- If `instance-lock` stops while `doop` runs, `doop` keeps running without the guard; restart
  the stack.
