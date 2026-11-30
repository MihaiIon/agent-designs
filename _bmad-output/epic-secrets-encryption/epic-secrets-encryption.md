---
type: epic
title: "Credentials users connect are encrypted at rest in the shared database"
parent: none
sources: []
companions: []
after: [epic-shared-design-canvas]
refined: true
risk: low
status: todo
---

# Credentials users connect are encrypted at rest in the shared database

## Description

Doop seals the credentials it keeps on behalf of its users (model-account keys and tokens, integration tokens, GitHub PATs, Linear and Slack installations, webhook signing secrets) with AES-256-GCM when `SECRETS_ENCRYPTION_KEYS` is set (`server/secretBox.ts`). The Agents Design stack does not set it, so the server boots with `SECRETS_ENCRYPTION_KEYS unset — user credentials are stored unencrypted`, and anything connected in Doop's settings would sit in plain text in Supabase.

Today nothing is stored: agents connect over MCP from each person's own machine and their model keys never reach Doop. This epic closes the gap before anyone connects a model account or an integration in Doop itself.

## Outcome

A copy of the Supabase database (a backup, a leaked connection string) yields only ciphertext for user credentials.

## Requirements

- R1: The compose stack passes `SECRETS_ENCRYPTION_KEYS` from `.env` to the `doop` service.
- R2: `example.env` and `install.md` document the key: format `<id>:<base64 of 32 bytes>` (`openssl rand -base64 32`), the same value on every machine, kept with the other `.env` values in a password manager.
- R3: The boot warning about unencrypted credentials no longer appears.

## Constraints

- C1: The key never enters git; it lives only in the ignored `.env`.
- C2: Losing the key makes sealed values unreadable: the docs say so, and say how to rotate (new key first, old one kept until the boot backfill has re-sealed every row).

## Done when

- `docker compose logs doop` shows no `SECRETS_ENCRYPTION_KEYS unset` warning.
- A model key connected in Doop's settings is stored as `enc:v1:<id>:…` in Postgres and still works after restarting the stack on the other machine.

## Boundaries

- Touch point: `deploy/agents-design/docker-compose.yml`, `deploy/agents-design/example.env`, `install.md`; owner: epic-secrets-encryption
- Must not change: Doop's server code; `secretBox.ts` and the boot backfill already do the work.
- Non-goal: a key manager or vault; `.env` plus a password manager is enough for two people.

## References

- code — server/secretBox.ts (sealing, key ids, rotation), server/secretBackfill.ts (re-seals at boot), server/env.ts (key format)

## Notes

- Assumption: plaintext values already stored when the key is first set are sealed by the boot backfill.
