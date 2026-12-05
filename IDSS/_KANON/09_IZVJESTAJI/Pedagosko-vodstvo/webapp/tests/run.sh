#!/usr/bin/env bash
# Testovi aplikacije Pedagoško vodstvo (revizija 05.12.2026.; radi na Linuxu i u Git Bashu na Windowsu).
# Upotreba: tests/run.sh
#
# Slojevi:
#   1. Statika: node --check za src/*.js; build u privremenu datoteku i poređenje s index.html.
#   2. Baza (lokalni PostgreSQL, SAMO sintetički podaci; baza se pravi iznova):
#        10_tok.sql, 20_kpi.sql (psql), 30_tok.py (tok izvještaja), 40_napad.py (prava i napadi),
#        50_zastita.py (nepromjenjivost u bazi, veličina, provjera unosa: migracija 007),
#        60_kalendar.py (školski kalendar sve tri ustanove: migracija 008).
#      Postavke: PSQL=<putanja do psql>, PGHOST, PGPORT, PGUSER, PGPASSWORD (zadano 'pg'), PV_TEST_DB (zadano pv_test).
#   3. Preglednik: tests/e2e/tok.py (Playwright + Chromium) nad istom lokalnom bazom.
#   PYTHON=<putanja do pythona> bira interpreter (zadano python3, pa python).
#   Preskače se samo sloj čiji alat nije instaliran (ispisuje NOT RUN).
set -u -o pipefail
cd "$(dirname "$0")/.."
PY="${PYTHON:-$(command -v python3 || command -v python)}"   # PYTHON=<putanja> ako je Playwright u drugom Pythonu
export PYTHONUTF8=1 PYTHONIOENCODING=utf-8 PGCLIENTENCODING=UTF8 PGPASSWORD="${PGPASSWORD:-pg}"
PSQL="${PSQL:-psql}"; export PSQL
fail=0
step() { printf '\n== %s ==\n' "$1"; }

step "Statika: sintaksa JS"
for f in src/*.js; do
  node --check "$f" && echo "OK   $f" || { echo "FAIL $f"; fail=1; }
done

step "Statika: index.html odgovara izvornom kodu (src/ + build.py)"
TMPB="$("$PY" -c 'import tempfile,os;print(os.path.join(tempfile.gettempdir(),"pv_build_check.html"))')"
"$PY" build.py --out "$TMPB" >/dev/null && cmp -s "$TMPB" index.html && echo "OK   index.html je aktuelan" \
  || { echo "FAIL index.html nije sastavljen iz trenutnog src/ (pokrenite: python build.py)"; fail=1; }

step "Baza: SQL i Python testovi"
if "$PSQL" --version >/dev/null 2>&1; then
  "$PY" -c "import sys; sys.path.insert(0,'tests'); import lib; lib.reset()" || fail=1
  for f in tests/10_tok.sql tests/20_kpi.sql; do
    "$PSQL" -X -q -At -h "${PGHOST:-localhost}" -p "${PGPORT:-5432}" -U "${PGUSER:-postgres}" -d "${PV_TEST_DB:-pv_test}" \
      -v ON_ERROR_STOP=1 -f "$f" | tail -1 || { echo "FAIL $f"; fail=1; }
  done
  "$PY" tests/30_tok.py || fail=1
  "$PY" tests/40_napad.py || fail=1
  "$PY" tests/50_zastita.py || fail=1
  "$PY" tests/60_kalendar.py || fail=1
else
  echo "NOT RUN  psql nije dostupan (postavite PSQL=<putanja do psql> i podatke o lokalnoj bazi)"
fi

step "Preglednik (Playwright, lokalna baza)"
if "$PY" -c "import playwright" 2>/dev/null && "$PSQL" --version >/dev/null 2>&1; then
  "$PY" tests/e2e/tok.py || fail=1
else
  echo "NOT RUN  Playwright ili psql nisu instalirani (pip install playwright && playwright install chromium)"
fi

printf '\n== REZULTAT: %s ==\n' "$([ "$fail" -eq 0 ] && echo PASS || echo FAIL)"
exit "$fail"
