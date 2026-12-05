# IDSS Pedagoško vodstvo — Web aplikacija

Interna web aplikacija za **Aminu Habul**, nositeljicu funkcije pedagoškog liderstva (pedagoško vodstvo) za **Internationale Deutsche Schule Sarajevo (IDSS)** i **International Montessori House (IMH)**: kontinuirano evidentiranje, mjesečno izvještavanje upravi, praćenje ukupnog pedagoškog statusa obje ustanove, harmonizaciju, mentorstvo, radionice, razvoj potencijala, tri tranzicijska procesa, registar preporuka i rizika te arhivu s poređenjem perioda.

Izvorni mandati: `ACA_MANDATE_AMINA_HABUL_PEDAGOSKO_LIDERSTVO_WEB_APP_v1.0.0.md` i `Plan_pedagoskog_liderstva_Amina_Habul_IDSS_IMH.pdf` (arhivirani nalazi u `mandates/`).

## Arhitektura — isti institucionalni obrazac kao Pedagog i Psiholog

- **Frontend:** jedna samostalna datoteka `index.html` (CSS i JavaScript ugrađeni, bez vanjskih biblioteka, fontova i CDN-ova). Jedini vanjski resurs je logotip IDSS-a.
- **Backend:** Supabase (PostgreSQL + Auth), **nova shema `lider`** u postojećem projektu, sve funkcije prefiksa `idss_pv_*`. Sva pravila (validacija, rokovi, statusi, ovlaštenja) izvršavaju se na serveru; klijent ih samo prikazuje.
- **Sav tekst u aplikaciji je na bosanskom jeziku (latinica).** Kod i tehnička dokumentacija su na engleskom.
- **Bez demo režima:** prijava isključivo e-poštom i lozinkom; postavke veze su ugrađene pri buildu (DEC-24, DEC-27, DEC-33).
- **Zaštita baze (revizija 05.12.2026., DEC-30):** klijent poziva samo `public.idss_pv_*` (SECURITY DEFINER, prazan `search_path`); šema `lider` je potpuno zatvorena za `anon` i `authenticated`, a svaka ulazna tačka sama provjerava ulogu.

## Uloge

| Uloga | Pristup |
|---|---|
| `lider` (Amina Habul) | Unos i uređivanje aktivnosti, KPI podataka, mentorskih sesija, radionica, potencijala, tranzicija, preporuka i rizika; mjesečni izvještaj (nacrt → predaja); arhiva |
| `direktor` | **Sva prava i svi uvidi** (odluka direktora 05.12.2026., DEC-35, `006_direktor_sva_prava.sql`): svi ekrani uključujući Administraciju; uređivanje i predaja izvještaja; upis u sve registre i brisanje bilo kojeg zapisa; vraćanje na doradu, odobravanje i zaključavanje perioda. Sve radnje se bilježe u revizorskom tragu |
| `admin` | Samo tehnička administracija (prikaz postavki); **nema pristup izvještajima, KPI-jevima ni registrima** (odluka direktora D2, DEC-31). Administrator sistema je direktor (`direktor@idss.ba`); zasebni nalog s ulogom `admin` se trenutno ne koristi. Postavke, profili i neradni dani mijenjaju se u SQL Editoru. |

## Postavljanje Supabase-a (jednokratno)

1. Supabase Dashboard → **SQL Editor** → nova baza: pokrenite `supabase/ALL_001-008.sql` (ili 001–008 redom). Skripte se mogu ponavljati.
   - Postojeća baza: redom samo migracije koje nedostaju — `005_sigurnost_kpi.sql` (povrat `005_povrat.sql`), `006_direktor_sva_prava.sql` (povrat `006_povrat.sql`), `007_zastita_i_provjera.sql` (povrat `007_povrat.sql`: nepromjenjivost traga, snimaka i predatih izvještaja u bazi, ograničenje veličine i provjera unosa u registre), `008_kalendar.sql` (povrat `008_povrat.sql`: školski kalendar IDSS, predškolske grupe i IMH; praznici ostaju i poslije povrata). 005–007 mijenjaju samo funkcije, okidače i prava; 008 samo dodaje podatke.
   - Zbirne datoteke `ALL_001-008.sql` i `005_povrat.sql` se ne uređuju ručno: `python supabase/sastavi.py`.
   - Javne RPC ulazne tačke `public.idss_pv_*` (obrazac Psiholog) — šemu `lider` **ne treba** dodavati u *Data API → Exposed schemas* (DEC-28); ako je dodana, može se ukloniti, jer je ionako zatvorena (DEC-30).
2. **Authentication → Users → Add user**: kreirajte račune za lidera i direktora (e-pošta + lozinka):
   - `amina.habul@outlook.com` (lider — Amina Rizvan Habul),
   - `direktor@idss.ba` (direktor — Davor Mulalić).
   (Račun mora prvo postojati u Auth-u; admin nalog se definiše kod primopredaje — DEC-13.)
3. Dodijelite uloge u SQL Editoru:
   ```sql
   select lider.idss_pv_dodaj_profil('amina.habul@outlook.com', 'Amina Rizvan Habul', 'lider', '2027-01-04');
   select lider.idss_pv_dodaj_profil('direktor@idss.ba', 'Davor Mulalić', 'direktor', '2027-01-04');
   ```
   (posljednji argument je datum početka mandata — iz njega se računaju pregledi 30/90/180 dana; račun bez profila nema pristup).
4. Neradni dani su već seed-ovani skriptom (identno aplikaciji Pedagog). Dopunite po školskom kalendaru:
   ```sql
   insert into lider.neradni_dani (datum, naziv) values ('2027-03-01', 'Dan nezavisnosti BiH');
   ```
5. Otvorite aplikaciju → prijava e-poštom i lozinkom (veza je već ugrađena u `index.html`).
6. (Preporuka) U Auth postavkama isključite javnu registraciju (Sign-ups).

Veza se ugrađuje pri buildu: `python build.py` (zadano: produkcijski projekat i njegov javni anon ključ; drugi projekat: `--url https://<ref>.supabase.co --kljuc <ANON_KLJUC>`). `service_role` se nikad ne ugrađuje. Panel „Postavke veze“ i demo režim ne postoje (DEC-24, DEC-27, DEC-33).

## Proces mjesečnog izvještavanja

Izvještaj ima obavezne cjeline A–N (mandat §5.3), uključujući centralnu analitičku cjelinu **„Ukupni pedagoški status i harmonizacija IDSS-a i IMH-a“** (Činjenica → Značenje → Potreba → Mjera → Odgovornost → Rok → Provjera). Rok predaje: **5. dan sljedećeg mjeseca ili prvi radni dan poslije** (konfigurabilno, računa server kroz `lider.rok_podnosenja`). Statusi: `nacrt → podnesen → vracen → ponovo podnesen → odobren → zakljucan`. Predati izvještaj je nepromjenjiv — svaka predaja kreira snimak (`izvjestaj_snimci`); vraćanje čuva prethodnu verziju i napomenu direktora.

Za predaju su obavezni (provjeravaju i preglednik i server, DEC-30): **B** najvažnija postignuća i prioriteti za naredni mjesec; **E** najmanje jedan popunjen analitički red; **N** opća procjena i fokus narednog mjeseca. Lider uređuje i podnosi; direktor vraća, odobrava i zaključava.

## KPI i pragovi

- Ispunjenost pokazatelja (najviše 100 %): cilj „≥ N mjesečno“ ili „≥ N %“ → stvarno / N × 100; „da/ne“ → 100 ili 0.
- **Ukupni procenat = prosječna ispunjenost primjenjivih pokazatelja** (odluka direktora D1a, DEC-32). Primjer: opažanja 2 od 4 (50 %) i izvještaj na vrijeme (100 %) → 75 %.
- Zeleno ≥ 80 %, žuto 50–79 %, crveno < 50 %.
- `N/A` i `MISSING_DATA` se ne računaju kao nula i ne ulaze u obračun.
- **Safety & Compliance Override:** ozbiljan propust zaštite djece, sigurnosti ili zakonske usklađenosti (`kritican_propust`) je direktan neuspjeh relevantnog kriterija — nezavisno od ukupnog procenta.

## Provjere

Svi testovi rade nad **lokalnom** PostgreSQL bazom sa **sintetičkim** podacima (baza se svaki put pravi iznova); produkcija se ne dira.

```bash
python build.py                          # sastavlja index.html iz src/ (LF krajevi redova i na Windowsu)
python supabase/sastavi.py               # sastavlja ALL_001-008.sql i 005_povrat.sql
PSQL=<putanja do psql> PGHOST=127.0.0.1 PGPORT=5432 bash tests/run.sh   # sve provjere
```

| Test | Šta provjerava |
|---|---|
| `tests/10_tok.sql` | šema, RLS, kalendar i rokovi |
| `tests/20_kpi.sql` | obračun KPI (D1a), N/A i MISSING_DATA, Safety & Compliance Override |
| `tests/30_tok.py` | cijeli tok: nacrt → validacija → predaja → vraćanje → ponovna predaja → odobrenje → zaključavanje; registri; KPI na početnoj |
| `tests/40_napad.py` | neprijavljen pristup, tuđi račun, neaktivan profil, admin (D2), zamjena uloga, direktan pristup šemi `lider`, katalog prava |
| `tests/50_zastita.py` | 007: trag, snimci i predat/odobren/zaključan izvještaj nepromjenjivi i za direktan SQL; veličina nacrta i registra; poruka uz polje pri pogrešnom tipu |
| `tests/60_kalendar.py` | 008: školski kalendar sve tri ustanove, pristup po ulogama, praznici i rokovi, ponovno pokretanje i povrat |
| `tests/e2e/tok.py` | preglednik (Playwright): svi ekrani lidera i direktora, predaja kroz stranicu, KPI, školski kalendar, admin, sesija pri prekidu mreže i isteku prijave |

Zajednički alati: `tests/lib.py` (postavke baze preko okruženja), `tests/00_okvir.sql` (simulacija Supabase uloga i `auth.uid()`), `tests/e2e/okvir.py` (presretanje Supabase zahtjeva prema lokalnoj bazi).

## Objava (GitHub Pages)

Workflow `.github/workflows/deploy-pedagog.yml` (u korijenu CANON-a) objavljuje Pedagog na korijenu stranice, Psiholog na `/Psiholog/` i Pedagoško vodstvo na `/Pedagosko-vodstvo/` pri svakom pushu na `main`.
