# Školski kalendar (zajednički za Pedagog, Psiholog i Pedagoško vodstvo)

Izvor: službeni Excel kalendar škole, `IDSS_&_IMH_School_Calendar_2026-2027_FINAL.xlsx`, s listovima `IDSS`, `IDSS_Preschool` i `IMH`.

## Ko vidi šta
Odluka direktora od 05.12.2026.:

| Aplikacija | Ustanove | Stavki |
|---|---|---|
| Pedagog | IDSS osnovna škola, IDSS predškolska grupa | 74 |
| Psiholog | IDSS osnovna škola, IDSS predškolska grupa | 74 |
| Pedagoško vodstvo | IDSS osnovna škola, IDSS predškolska grupa, vrtić IMH | 102 |

## Pravila
Odluke direktora od 05.12.2026.:
- **Neradni dani su samo praznici.** Samo oni pomjeraju rokove predaje i dopune izvještaja. Za 2026/2027 to je 12 datuma, isti u sve tri aplikacije:
  - 25.11.2026.
  - 25.12.2026.
  - 1.1., 7.1. i 1.3.2027.
  - 9.3. i 28.3.2027.
  - 1–3.5.2027.
  - 16. i 17.5.2027.
- Raspusti ne pomjeraju rokove, jer osoblje tada radi.
- „Staff Training“ je radni dan za osoblje (vrsta `NENASTAVNI`).
- Svi ostali datumi se samo prikazuju na ekranu „Školski kalendar“. To su raspusti, događaji, projekti i važni datumi.
- Migracije samo dodaju podatke (`on conflict do nothing`). Postojeći neradni dani i njihovi nazivi se ne mijenjaju. Već upisani rokovi postojećih izvještaja se također ne mijenjaju.

## Postupak (nova školska godina)
1. Pročitajte Excel u JSON. Ovaj korak treba paket `openpyxl`:
   ```
   python procitaj_excel.py <kalendar.xlsx> kalendar_GGGG_GGGG.json
   ```
2. Provjerite ispis, a posebno napomene o izvoru.
3. Generišite SQL za sve tri aplikacije:
   ```
   python generisi_sql.py kalendar_GGGG_GGGG.json
   ```
   Skripta piše:
   - `Pedagog/webapp/supabase/005_kalendar.sql`
   - `Psiholog/webapp/supabase/dijelovi/06_kalendar.sql`
   - `Pedagosko-vodstvo/webapp/supabase/008_kalendar.sql`
4. Ponovo sastavite zbirne datoteke:
   - Pedagog i Pedagoško vodstvo: `python supabase/sastavi.py`
   - Psiholog: `python supabase/sastavi.py`
5. Pokrenite testove aplikacija.
6. Primjena na produkciju ide samo uz odobrenje direktora.

Ekran je zajednički:
- `kalendar_skola.js` i `kalendar_skola.css` se kopiraju u sve tri aplikacije naredbom `python provjeri_kopije.py`.
- `python provjeri_kopije.py --provjeri` samo provjerava da su kopije iste.
- Nakon kopiranja treba ponovo sastaviti `index.html` (`build.py`).

## Napomene o izvornoj tabeli 2026/2027
Ove stavke treba provjeriti i ispraviti u Excelu. Na podatke u aplikacijama ne utiču.
- **List IMH:** 18.12.2026. je petak, a u tabeli piše „Th“ (četvrtak).
- **List IDSS_Preschool:** blok napomena (kolone AL–AN, redovi 30–39) sadrži datume iz 2026. godine, zaostale iz prošle godine. Ti datumi nisu preuzeti.
- **Listovi IDSS_Preschool i IMH:** legenda ne navodi pravoslavni Božić. Zato 7.1.2027. nije označen kao praznik za te ustanove. Neradni dani su ipak zajednički za cijelu školu, pa i za njih vrijedi isti spisak od 12 datuma.
- **List IDSS:** oznaka „Summer Holidays“ počinje 22.6.2027., a boja raspusta tek 1.7.2027. Preuzeta je oznaka, pa ljetni raspust ide od 22.6.
