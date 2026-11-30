# Agents Design deployment

One Doop server shared by two collaborators and their coding agents, with all state in a
dedicated Supabase project: Postgres for canvases and accounts, Storage (S3-compatible) for
uploaded assets and thumbnails. The machine running the server keeps nothing, so the same
stack starts on any collaborator's machine.

Planning: [`_bmad-output/epic-shared-design-canvas/`](../../_bmad-output/epic-shared-design-canvas/).

## Why only one server

Doop keeps canvases in process memory, loaded from the database at boot, and its realtime
rooms live in that process. Two servers on one database never see each other's edits and
overwrite them. Many clients (browsers, agents over MCP) share one server instead.

`instance-lock` enforces this: it holds a Postgres advisory lock for as long as the stack
runs, and `doop` starts only once the lock is held. A second stack, anywhere, exits with
`REFUSED: another Agents Design Doop server already holds the instance lock.` Postgres frees
the lock when that connection closes (stop, crash, lost network).

## Supabase project (once)

1. Create a project with the Data API disabled (Doop talks to Postgres directly; the Data API
   would expose its tables to the publishable key).
2. Create a private Storage bucket named `doop-assets`.
3. Storage > Settings > S3 Connection: enable the S3 protocol and create an access key pair.

## Run

Requires Docker. From this folder:

```bash
cp example.env .env   # then fill it in; see the comments in example.env
docker compose up -d --build
docker compose logs -f instance-lock doop
```

Doop answers at <http://localhost:4400>. Migrations run at boot.

To move to another machine: `docker compose down` here, then `docker compose up -d` there with
the same `.env` values (share them through a password manager, never through git).

## Notes

- `S3_FORCE_PATH_STYLE=true` is set by the compose file: Supabase Storage only accepts
  path-style S3 URLs.
- The session pooler gives each client connection its own server connection; the free plan's
  pool is small, and the lock plus Doop's pool fit in it.
- If `instance-lock` stops while `doop` runs, `doop` keeps running without the guard; restart
  the stack.
