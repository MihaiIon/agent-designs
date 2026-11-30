# Install: Agents Design on Supabase

The steps we followed to run this fork of Doop as one shared server backed by a Supabase
project. The deployment files live in [`deploy/agents-design/`](deploy/agents-design/); the
planning in [`_bmad-output/epic-shared-design-canvas/`](_bmad-output/epic-shared-design-canvas/).

This repository is a public fork. Never commit secrets, the Supabase project ref or the
tailnet name: they live only in `deploy/agents-design/.env`, which git ignores.

> **For agents:** the shared instance is already deployed. Use its Tailscale Service URL
> (the `BETTER_AUTH_URL` value in `deploy/agents-design/.env`; MCP at `<url>/mcp`). Do NOT
> run `docker compose up` in `deploy/agents-design/` on a workstation — that folder is for
> the designated host machine only, and `instance-lock` refuses a second server anyway.
> Local development of this repo uses `bun install && bun run dev` (embedded pglite,
> unrelated to the shared deployment).

## 1. Repository

```bash
git clone https://github.com/MihaiIon/agent-designs.git
cd agent-designs
git remote add upstream https://github.com/kgoedecke/doop.git
```

Pull upstream updates with `git fetch upstream && git merge upstream/main`. Our changes stay
mergeable: new files sit under `deploy/agents-design/`, and server changes are env-gated and
off by default. So far there is one: `S3_FORCE_PATH_STYLE` in `server/env.ts` and
`server/storage.ts`.

## 2. Supabase project (once, shared by everyone)

1. Create a project (free plan, Postgres 17). On the creation form, **disable the Data API**:
   Doop talks to Postgres directly, and the Data API would expose its tables to the
   publishable key.
2. Note the database password. Keep it in a password manager.
3. Storage: create a **private** bucket named `doop-assets`.
4. Storage > Settings > S3 Connection: enable the S3 protocol, note the endpoint and region,
   and create an access key pair (shown once).
5. Connect > **Session pooler**: copy the connection string. The pooler host looks like
   `aws-<n>-<region>.pooler.supabase.com`, port `5432`. Use the session pooler, not the
   direct connection (IPv6 only) or the transaction pooler (port 6543, which breaks the
   instance lock and Doop's sessions).

## 3. Tailscale (once, shared by everyone)

Doop is reached only over the tailnet, at the Tailscale Service `svc:agent-designs`:
`https://agent-designs.<tailnet>.ts.net`, with an HTTPS certificate from Tailscale. Whichever
machine runs the stack joins as its own tagged node and hosts the Service, so the name never
changes when the server moves.

1. Create the tailnet at <https://login.tailscale.com>.
2. DNS: enable **MagicDNS** and **HTTPS Certificates**. Note the tailnet DNS name
   (`<tailnet>.ts.net`).
3. Access controls: add to the policy file, keeping the rest:
   ```json
   "tagOwners": {
     "tag:agent-designs": ["autogroup:admin"]
   },
   "autoApprovers": {
     "services": {
       "svc:agent-designs": ["tag:agent-designs"]
     }
   }
   ```
   Only tagged nodes may host a Service; auto-approval spares approving each machine by hand.
4. Services > Advertise > Define a Service: name `agent-designs`, port `tcp:443`.
5. Settings > Keys: generate an auth key, **reusable**, **not ephemeral**, tagged
   `tag:agent-designs`. One key for every machine (people never use it: it is the server's). A
   machine uses it only on its first start, then keeps its identity in the `tailscale-state`
   volume, so the key expiring only matters for a new machine.
6. Users > Invite the other collaborator.
7. **Each person installs the Tailscale app on their own computer** and signs in with their
   own account (macOS: the App Store, or `brew install --cask tailscale`; other systems:
   <https://tailscale.com/download>). The `tailscale` container in this stack puts only the
   server on the tailnet, not the computer it runs on: a browser or a coding agent reaches
   `agent-designs.<tailnet>.ts.net` only from a device where the app is connected. Check with
   the app's menu showing "Connected", or `tailscale status` listing the `agent-designs-*` node.
   Let the app start at login: it is how that computer reaches Doop, whichever machine runs the
   server, and the container cannot start it (a container never starts apps on its host).

## 4. Local configuration (each machine)

Requires Docker: Docker Desktop on macOS, Docker Desktop with the WSL 2 backend on Windows.

```bash
cd deploy/agents-design
cp example.env .env
```

On Windows, run the commands in PowerShell (`cp` works there) or a WSL terminal. The shell
scripts must keep Unix line endings, or the containers fail with `/bin/sh: ... \r: not found`;
`deploy/agents-design/.gitattributes` forces this on checkout. A clone made before that file
existed needs `git rm --cached -r deploy/agents-design && git reset --hard` (with no local
changes) to rewrite them. `openssl` is not needed on Windows: `BETTER_AUTH_SECRET` is generated
once and shared.

Fill in `.env` (the comments in `example.env` say where each value comes from):

| Key                                        | Value                                                                                                      |
| ------------------------------------------ | ---------------------------------------------------------------------------------------------------------- |
| `DATABASE_URL`                             | Session pooler string with the password, keeping `?uselibpqcompat=true&sslmode=require`                    |
| `S3_ENDPOINT`                              | `https://<project-ref>.storage.supabase.co/storage/v1/s3`                                                  |
| `S3_REGION`                                | The project's region, e.g. `us-east-1`                                                                     |
| `S3_ACCESS_KEY_ID`, `S3_SECRET_ACCESS_KEY` | The S3 key pair                                                                                            |
| `BETTER_AUTH_SECRET`                       | `openssl rand -hex 32`, generated once and **identical on every machine**                                  |
| `BETTER_AUTH_URL`                          | `https://agent-designs.<tailnet>.ts.net`, the Service name (the Tailscale container refuses anything else) |
| `TS_AUTHKEY`                               | The Tailscale auth key                                                                                     |
| `TS_HOSTNAME`                              | This machine's node name, e.g. `agent-designs-<your-name>`                                                 |
| `ADMIN_EMAILS`                             | Optional, and inert here: without SMTP Doop cannot verify the address and promotes nobody (see step 6)     |
| `SIGNUP_EMAIL_DOMAINS`                     | Leave empty until both accounts exist (see step 6)                                                         |

Share the filled `.env` values through a password manager, never through git or chat.

## 5. Start

```bash
docker compose up -d --build
docker compose logs -f instance-lock tailscale doop
```

Startup order: `instance-lock` takes the lock, then `tailscale` joins the tailnet and advertises
the Service, then `doop` starts inside Tailscale's network namespace. A machine refused the lock
never advertises the Service.

Doop is then at `https://agent-designs.<tailnet>.ts.net` from any device on the tailnet, and at
`http://localhost:4400` on the machine running it (set `DOOP_PORT` if 4400 is taken, e.g. by a
plain local Doop). Sign in through the Tailscale name: it is the one auth is configured for.

`tailscale/start.sh` writes the Serve config at startup from `BETTER_AUTH_URL`, since that config
names the Service's full DNS name and so the tailnet, which stays out of git.

The very first request to the Service name takes about 30 seconds: Tailscale is issuing its
HTTPS certificate. Later requests answer at once.

Because `doop` uses Tailscale's network, recreate both when Tailscale restarts:
`docker compose up -d --force-recreate tailscale doop`.

Expected logs:

- `instance-lock`: `instance lock acquired: this machine runs the Agents Design Doop server`
- `tailscale`: `EditPrefs: MaskedPrefs{AdvertiseServices=["svc:agent-designs"]}`, and
  `docker compose exec tailscale tailscale serve status` shows the Service proxying to
  `http://127.0.0.1:4400`
- `doop`: `doop server http://localhost:4400`, then the MCP endpoint at `/mcp`. Migrations run
  at boot.

## 6. Accounts, then close sign-ups

1. Each collaborator signs up in Doop with an email and a password of their own. Without SMTP
   there is no email verification, so the account works at once. Passwords are stored hashed in
   Postgres; nobody can read them back.
2. Make the admins: `ADMIN_EMAILS` does nothing without SMTP, so set the role in the database
   (Supabase SQL editor):
   ```sql
   update public."user" set role = 'admin' where lower(email) in ('<email-1>', '<email-2>');
   ```
3. Close sign-ups. Doop has no switch for it, only the domain allowlist, which it checks when an
   account is created (existing accounts keep signing in). Point it at a domain nobody can own
   (`.invalid` is reserved) in `.env`:
   ```
   SIGNUP_EMAIL_DOMAINS=signups-closed.invalid
   ```
   then recreate the server (the lock keeps running): `docker compose up -d doop`. A new sign-up
   now fails with `Sign up is restricted to @signups-closed.invalid email addresses.` To let
   someone in later, empty the value, recreate, let them sign up, and set it back.

Forgotten password: without SMTP the reset email is written to the server log, link included
(valid one hour): `docker compose logs doop | grep -A3 "Reset your doop password"`.

## 7. Checks we ran (2026-11-29 and 30)

| Check                      | How                                                                                 | Result                                                                                                          |
| -------------------------- | ----------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------- |
| Schema created in Supabase | Count tables in `public` (SQL editor)                                               | 62 tables                                                                                                       |
| Instance lock held         | `select count(*) from pg_locks where locktype='advisory'`                           | 1                                                                                                               |
| Second server refused      | `docker compose -p agents-design-second run --rm --no-deps instance-lock`           | `REFUSED: another Agents Design Doop server already holds the instance lock.`                                   |
| Doop reachable             | `curl -o /dev/null -w '%{http_code}' http://localhost:4401/`                        | 200                                                                                                             |
| Storage through S3         | Put, get and delete an object using `server/storage.ts` inside the `doop` container | `mode bucket`, round trip ok                                                                                    |
| Service advertised         | `docker compose exec tailscale tailscale serve status`                              | `https://agent-designs.<tailnet>.ts.net (tailnet only) (svc:agent-designs)` proxying to `http://127.0.0.1:4400` |

## 8. Move to another machine

```bash
docker compose down        # on the machine that runs it now: releases the lock, withdraws the Service
docker compose up -d       # on the other machine, with the same .env values except TS_HOSTNAME
```

The new machine joins the tailnet as its own node with the shared key and takes over the
Service; people keep the same address.

Only one server may run against the database at a time: Doop keeps canvases in memory, and
two servers would overwrite each other. The lock enforces this. Postgres releases it when the
connection closes (stop, crash, lost network).

## 9. Known warnings at boot

- `ADMIN_EMAILS is set but no SMTP is configured`: nobody is promoted to admin automatically.
  Set the role directly in the database, or configure SMTP.
- `SECRETS_ENCRYPTION_KEYS unset`: credentials that users connect (model accounts, etc.) are
  stored unencrypted in Postgres. Set it before people connect their own keys.
- No `ANTHROPIC_API_KEY`: the built-in Doop Agent is off. Agents connected over MCP still work.

## Still to do

- Connect each collaborator's agent over MCP at `https://agent-designs.<tailnet>.ts.net/mcp`.
- Second collaborator: join the tailnet, sign up, become admin; then close sign-ups.
- Set `SECRETS_ENCRYPTION_KEYS` before anyone connects their own model keys.
- Run the stack on the Windows PC, and time a move between the two machines.

Done: the Service name opens from a device on the tailnet, and the first account signed up
through it (2026-11-30).
