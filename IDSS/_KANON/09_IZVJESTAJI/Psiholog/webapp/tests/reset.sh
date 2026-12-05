#!/bin/bash
# Nova prazna testna baza psih_test (okvir + cijela šema). Samo lokalna baza, sintetički podaci.
# Veza kroz PGHOST, PGPORT, PGUSER, PGPASSWORD; PSQL = putanja do psql (zadano: psql iz PATH-a).
set -e
PSQL=${PSQL:-psql}
export PGCLIENTENCODING=UTF8
export PGOPTIONS="${PGOPTIONS:-} -c client_min_messages=warning"
D=$(cd "$(dirname "$0")/.." && pwd)
"$PSQL" -X -q -v ON_ERROR_STOP=1 -d postgres -c 'drop database if exists psih_test' -c 'create database psih_test'
for f in "$D/tests/00_okvir.sql" "$D/supabase/PSIH_1_BAZA.sql"; do
  "$PSQL" -X -q -v ON_ERROR_STOP=1 -d psih_test -f "$f" >/dev/null
done
echo reset-ok
