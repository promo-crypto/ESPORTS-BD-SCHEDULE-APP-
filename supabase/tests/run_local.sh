#!/usr/bin/env bash
# Local verification: fresh DB + stubbed auth schema + migrations + tests. Not a real Supabase project.
set -e
DIR="$(cd "$(dirname "$0")/.." && pwd)"
Q="psql -h /tmp/pg -p 5433 -v ON_ERROR_STOP=1 -q"
$Q -d postgres -c "drop database if exists t" -c "create database t"
$Q -d t -c "do \$\$ begin
  if not exists (select 1 from pg_roles where rolname='anon') then create role anon nologin; end if;
  if not exists (select 1 from pg_roles where rolname='authenticated') then create role authenticated nologin; end if;
  if not exists (select 1 from pg_roles where rolname='service_role') then create role service_role nologin bypassrls; end if;
end \$\$;"
$Q -d t -f "$DIR/tests/00_supabase_stub.sql" 2>&1 | grep -v "already exists" || true
for f in "$DIR"/migrations/*.sql; do echo "applying $(basename $f)"; $Q -d t -f "$f"; done
for tf in "$DIR"/tests/0[1-9]_*.sql; do psql -h /tmp/pg -p 5433 -d t -q -f "$tf"; done 2>&1 2>&1 | grep -E "PASS|FAIL|ERROR" | sed "s/^.*NOTICE:  //"
