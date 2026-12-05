#!/bin/bash
# Pokreće SQL testove (iz direktorija tests/) nad jednom svježom bazom, redom kojim su navedeni.
#   ./run.sh                      → (10_tok + 20_rizici), 40_napad, 60_kalendar; svaka grupa na svježoj bazi
#   ./run.sh 10_tok.sql 20_rizici.sql
# 20_rizici nastavlja na stanje koje ostavi 10_tok. Varijable veze: vidi reset.sh.
cd "$(dirname "$0")"
if [ $# -eq 0 ]; then
  g=0; for grupa in '10_tok.sql 20_rizici.sql' 40_napad.sql 60_kalendar.sql; do bash ./run.sh $grupa || g=$((g + 1)); done
  exit $g
fi
bash ./reset.sh >/dev/null || { echo 'Baza se ne može pripremiti (vidi reset.sh).'; exit 2; }
PSQL=${PSQL:-psql}
export PGCLIENTENCODING=UTF8
greske=0
for f in "$@"; do
  "$PSQL" -X -q -d idss_test -v ON_ERROR_STOP=1 -f "$f" 2>&1 || greske=$((greske + 1))
done
exit $greske
