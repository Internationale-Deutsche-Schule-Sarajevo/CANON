# IDSS Psiholog — Mjesečni izvještaj

Zasebna web aplikacija (jedan HTML + Supabase) za mjesečno izvještavanje školskog psihologa direktoru. UI/UX, paleta i bodovanje (IDSS bodovi) isti kao u IDSS Pedagog (index-pogled.html); u 3D animaciji vrti se **grumen zlata**.
Isti Supabase projekat (`https://mundbastjijqnhpvdtzj.supabase.co`), ali odvojene tabele i funkcije (šema `psih`, `idss_psih_*`). IDSS Pedagog se ne dira.

Psiholog: Medina Karaga · psiholog@idss.ba

## Postavljanje (jednom)
0. Najlakše: korisnike napraviti u Authentication → Users, pa u SQL Editoru pokrenuti `supabase/PSIH_SVE_U_JEDNOM.sql` (baza + profili + neradni dani + provjera; može se ponavljati). Koraci 1–3 niže su isto to, pojedinačno.
1. SQL Editor: pokrenuti cijeli `supabase/PSIH_1_BAZA.sql`.
   - Postojeća baza: samo dijelovi koji nedostaju, npr. `supabase/dijelovi/06_kalendar.sql` (školski kalendar 2026/2027 i praznici; samo dodaje podatke) i `07_zastita.sql` (zabrana TRUNCATE nad tragom, snimcima i izvještajima). Povrat je naveden u zaglavlju svake datoteke.
   - `PSIH_1_BAZA.sql` i `PSIH_SVE_U_JEDNOM.sql` se ne uređuju ručno: `python supabase/sastavi.py` (spaja `supabase/dijelovi/`).
2. Authentication → Users → Add user: `psiholog@idss.ba` (Auto Confirm User). `direktor@idss.ba` već postoji.
3. SQL Editor: `lokalno/POSTAVI_PROFILE_PSIHOLOG.sql`, zatim `lokalno/NERADNI_DANI_PSIHOLOG.sql`.
4. Frontend: `index.html` (već sadrži URL i anon ključ). Ponovno sastavljanje iz `src/`: `python3 build.py` (opcije `--kljuc`, `--slika`, `--bez-slike`). Rezultat mora biti bajt-identičan objavljenoj stranici kad se `src/` ne mijenja.
5. AI ocjena (neobavezno, samo direktor@idss.ba): Edge Functions → nova funkcija `psih-ai-ocjena` → zalijepiti `supabase/functions/psih-ai-ocjena.ts` → Deploy; tajna `GEMINI_API_KEY`.

## Školski kalendar
Ekran „Školski kalendar“ prikazuje sve datume školske godine za IDSS i IDSS predškolsku grupu. Neradni su samo praznici (pomjeraju rokove); raspusti i stručno usavršavanje ne pomjeraju rokove (odluka direktora 05.12.2026.). Izvor i postupak: `../../kalendar/README.md`.

## Slika psihologa
Objavljena stranica koristi fotografiju `src/assets/psiholog.png` (prozirni PNG 447×520 px), bez zasebnih zjenica.
`python3 build.py` je uzima automatski kad postoji; `--bez-slike` daje neutralni zamjenski lik (`src/assets/portret.svg`).
Druga slika: `python3 build.py --slika druga.png` (opcionalno `--oko1`/`--oko2` zjenice 31×31 px na (128,152) i (212,163) za praćenje miša).

## Objava (GitHub Pages)
Aplikacija se objavljuje workflowom `.github/workflows/deploy-pedagog.yml` (isti workflow objavljuje i pedagoga): pri svakom pushu na `main` koji dira `Pedagog/webapp` ili `Psiholog/webapp`. Pedagog ostaje na korijenu stranice, a psiholog je na putanji `/Psiholog/` (`https://<organizacija>.github.io/CANON/Psiholog/`).

## Testovi
Potrebni su PostgreSQL (16 ili noviji), Python 3 s Playwrightom i Node.js 22+. Svaki test sam pravi praznu bazu `psih_test` (samo sintetički podaci).
Pristup bazi preko postavki okruženja (zadano: `psql`, `localhost:5432`, korisnik `postgres`, lozinka `pg`): `PSQL`, `PGHOST`, `PGPORT`, `PGUSER`, `PGPASSWORD`.
```
python3 tests/10_tok.py && python3 tests/30_napad.py && python3 tests/40_paritet.py && python3 tests/50_ai_funkcija.py && python3 tests/60_kalendar.py
node --experimental-strip-types tests/51_ai_funkcija.mjs && node --experimental-strip-types tests/52_ai_stvarna_mreza.mjs
python3 e2e/tok.py && python3 e2e/direktor.py
```
Snimci ekrana iz e2e testova idu u privremenu mapu sistema (`idss_psih_e2e`); ako ih okruženje ne može napraviti, test samo upozori.

