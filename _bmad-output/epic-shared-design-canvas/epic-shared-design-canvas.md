---
type: epic
title: "Both collaborators design live on one Doop instance backed by Supabase"
parent: none
sources: []
companions: []
after: []
refined: true
risk: medium
status: in-progress
---

# Both collaborators design live on one Doop instance backed by Supabase

## Description

Agents Design is the prerequisite to FOS (FOS PRD v0.3, section 5): a shared Doop canvas where two collaborators and their coding agents iterate on mockups that refine the FOS PRD. This epic moves Doop off its embedded PGlite and local disk onto a dedicated Supabase project (Postgres + Storage), packages it as a portable compose stack that any collaborator can start, and exposes the one running server privately through Tailscale at a stable address.

Doop keeps canvases in process memory, hydrated once at boot (`server/store.ts`), and its realtime rooms live in the process (`server/index.ts`). Two servers on the same database therefore never see each other's writes and silently overwrite them: there is exactly one server, and many clients (browsers and agents).

## Outcome

Mihai and his collaborator see and edit the same Doop canvases live, each from their own browser and their own coding agent, whichever of their machines hosts the server.

## Requirements

- R1: Doop persists all canvas, account and agent state in a dedicated Supabase Postgres project (`DATABASE_URL` via the session pooler).
- R2: Uploaded assets and frame thumbnails are stored in a Supabase Storage bucket through its S3-compatible endpoint, so no state lives on the host machine.
- R3: The same deploy folder (docker compose + `.env`) starts the instance on any collaborator's machine with no other change.
- R4: At most one Doop server runs against the shared database at a time; a second start is refused with a clear message.
- R5: The instance is reachable only inside the owner's Tailscale tailnet, at one stable HTTPS name (`agent-designs.<tailnet>.ts.net`) whichever machine hosts it.
- R6: Both collaborators sign in through the browser and each connects their own coding agent (Claude Code, Devin) to the instance's MCP endpoint.

## Constraints

- C1: The fork is public: no secret, connection string, project ref or tailnet name is committed; secrets live only in an ignored `.env` (template in `.env.example`).
- C2: Stay mergeable with upstream `kgoedecke/doop`: additions live under `deploy/agents-design/`; any server change is small, env-gated, default-off and upstreamable.
- C3: Supabase's Data API must not expose Doop's tables (disable the Data API, or remove `public` from the exposed schemas).
- C4: Free tiers only (Supabase free plan, Tailscale personal plan).

## Done when

- A frame with an uploaded image, created on machine A, is intact after stopping the stack there and starting it on machine B.
- Starting a second stack while one is running is refused, and the first instance keeps working.
- From the collaborator's machine, `https://agent-designs.<tailnet>.ts.net` serves Doop; from outside the tailnet it does not resolve.
- An edit made by one collaborator's agent through MCP appears live in the other collaborator's browser.
- `git grep` on the fork finds no secret, project ref or tailnet name; the Supabase Data API returns no Doop rows with the publishable key.

## Boundaries

- Touch point: `server/storage.ts`: S3 client options (path-style addressing); owner: epic-shared-design-canvas
- Touch point: `deploy/agents-design/`: compose stack, `.env.example`, scripts, README; owner: epic-shared-design-canvas
- Must not change: Doop's default behavior when the new env vars are unset (PGlite, disk storage, upstream `docker-compose.yml`).
- Non-goal: hosting on a cloud provider (the stack stays portable to one later, but no provider is set up here).
- Non-goal: anything in FOS itself (its own Supabase project, MCP server, web app).
- Non-goal: automatic failover between machines; switching hosts is a manual stop and start.

## References

- prd — https://github.com/MihaiIon/fos/blob/main/docs/prd.md, section 5 (Prerequisite: Agents Design project)
- code — server/store.ts (in-memory store hydrated at boot), server/index.ts (realtime rooms), server/db/index.ts (DATABASE_URL), server/storage.ts (S3 bucket env), server/env.ts

## Notes

- Decision: 2026-11-29: Keep the public fork (not a private copy) so upstream updates can be synced; secrets stay out of git.
- Decision: 2026-11-29: Host the single server on a collaborator's machine, exposed through Tailscale (not Cloudflare Tunnel), with a Tailscale sidecar in the compose stack for a stable name.
- Decision: 2026-11-29: Planning artifacts in this public fork are committed (they hold no secrets).
- Assumption: Supabase Storage S3 needs path-style addressing; Doop's S3Client does not set `forcePathStyle` today, so a small env-gated patch is likely needed.
- Assumption: Doop's boot migrations and node-postgres work through the Supabase session pooler (port 5432).
- Open question: Does Devin support remote HTTP MCP servers with Doop's agent-key auth? (collaborator's setup)
