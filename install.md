# Install: Agents Design on Supabase

The steps we followed to run this fork of Doop as one shared server backed by a Supabase
project. The deployment files live in [`deploy/agents-design/`](deploy/agents-design/); the
planning in [`_bmad-output/epic-shared-design-canvas/`](_bmad-output/epic-shared-design-canvas/).

This repository is a public fork. Never commit secrets, the Supabase project ref or the
tailnet name: they live only in `deploy/agents-design/.env`, which git ignores.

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

## 3. Local configuration (each machine)

Requires Docker.

```bash
cd deploy/agents-design
cp example.env .env
```

Fill in `.env` (the comments in `example.env` say where each value comes from):

| Key | Value |
| --- | --- |
| `DATABASE_URL` | Session pooler string with the password, keeping `?uselibpqcompat=true&sslmode=require` |
| `S3_ENDPOINT` | `https://<project-ref>.storage.supabase.co/storage/v1/s3` |
| `S3_REGION` | The project's region, e.g. `us-east-1` |
| `S3_ACCESS_KEY_ID`, `S3_SECRET_ACCESS_KEY` | The S3 key pair |
| `BETTER_AUTH_SECRET` | `openssl rand -hex 32`, generated once and **identical on every machine** |
| `ADMIN_EMAILS` | Optional, and inert here: without SMTP Doop cannot verify the address and promotes nobody (see step 5) |
| `SIGNUP_EMAIL_DOMAINS` | Leave empty until both accounts exist (see step 5) |

Share the filled `.env` values through a password manager, never through git or chat.

## 4. Start

```bash
docker compose up -d --build
docker compose logs -f instance-lock doop
```

If port 4400 is already taken, for example by a plain local Doop, choose another one:

```bash
DOOP_PORT=4401 BETTER_AUTH_URL=http://localhost:4401 docker compose up -d --build
```

Expected logs:

- `instance-lock`: `instance lock acquired: this machine runs the Agents Design Doop server`
- `doop`: `doop server http://localhost:4400`, then the MCP endpoint at `/mcp`. Migrations run
  at boot.

## 5. Accounts, then close sign-ups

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

## 6. Checks we ran (2026-11-29)

| Check | How | Result |
| --- | --- | --- |
| Schema created in Supabase | Count tables in `public` (SQL editor) | 62 tables |
| Instance lock held | `select count(*) from pg_locks where locktype='advisory'` | 1 |
| Second server refused | `docker compose -p agents-design-second run --rm --no-deps instance-lock` | `REFUSED: another Agents Design Doop server already holds the instance lock.` |
| Doop reachable | `curl -o /dev/null -w '%{http_code}' http://localhost:4401/` | 200 |
| Storage through S3 | Put, get and delete an object using `server/storage.ts` inside the `doop` container | `mode bucket`, round trip ok |

## 7. Move to another machine

```bash
docker compose down        # on the machine that runs it now: releases the lock
docker compose up -d       # on the other machine, with the same .env values
```

Only one server may run against the database at a time: Doop keeps canvases in memory, and
two servers would overwrite each other. The lock enforces this. Postgres releases it when the
connection closes (stop, crash, lost network).

## 8. Known warnings at boot

- `ADMIN_EMAILS is set but no SMTP is configured`: nobody is promoted to admin automatically.
  Set the role directly in the database, or configure SMTP.
- `SECRETS_ENCRYPTION_KEYS unset`: credentials that users connect (model accounts, etc.) are
  stored unencrypted in Postgres. Set it before people connect their own keys.
- No `ANTHROPIC_API_KEY`: the built-in Doop Agent is off. Agents connected over MCP still work.

## Next: Tailscale (story 2, not done yet)

A Tailscale sidecar will give the server a stable HTTPS name on the tailnet, so both
collaborators and their agents (over MCP) connect to it. `BETTER_AUTH_URL` will then be set
to that name.
