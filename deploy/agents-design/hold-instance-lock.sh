#!/bin/sh
# Holds a session-level Postgres advisory lock for as long as this container runs.
# Exits non-zero (so `doop` never starts) when another instance already holds it.
# The lock is released by Postgres as soon as this connection closes: stopping the
# stack, a crash or a lost network all free it for the next machine.
set -u
rm -f /tmp/instance-locked

# DATABASE_URL carries node-postgres options (uselibpqcompat) that libpq rejects:
# drop the query string and ask libpq for TLS directly.
export PGSSLMODE=require
psql "${DATABASE_URL%%\?*}" -X -q -v ON_ERROR_STOP=1 <<'SQL'
select pg_try_advisory_lock(hashtext('agents-design:doop-instance')) as got \gset
\if :got
  \echo 'instance lock acquired: this machine runs the Agents Design Doop server'
  \! touch /tmp/instance-locked
  \! sleep 2147483647
\else
  \echo 'REFUSED: another Agents Design Doop server already holds the instance lock.'
  \echo 'Stop the stack on the other machine (docker compose down) before starting it here.'
\endif
SQL

echo 'instance lock released or not acquired; exiting' >&2
exit 1
