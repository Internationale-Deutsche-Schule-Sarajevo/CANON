#!/bin/bash
# Ponovo kreira testnu bazu idss_test i učitava sve SQL datoteke redom (samo lokalna baza, sintetički podaci).
# Veza ide kroz standardne varijable PostgreSQL-a (PGHOST, PGPORT, PGUSER, PGPASSWORD);
# PSQL = putanja do psql (zadano: psql iz PATH-a). Radi na Linuxu, macOS-u i Windowsu (Git Bash).
set -e
PSQL=${PSQL:-psql}
export PGCLIENTENCODING=UTF8
export PGOPTIONS="${PGOPTIONS:-} -c client_min_messages=warning"
cd "$(dirname "$0")/.."
"$PSQL" -X -q -d postgres -c 'drop database if exists idss_test' -c 'create database idss_test'
for f in supabase/00_testni_okvir.sql supabase/001_osnova.sql supabase/002_validacija_bodovi.sql \
         supabase/003_rpc.sql supabase/004_sigurnost.sql supabase/005_kalendar.sql; do
  "$PSQL" -X -q -d idss_test -v ON_ERROR_STOP=1 -f "$f" >/dev/null
done
