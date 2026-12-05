# IDSS Pedagog — Mjesečni izvještaj

Web aplikacija u kojoj pedagog privatne osnovne škole podnosi mjesečni izvještaj direktoru, a direktor ga pregleda, vrati na dopunu ili odobri. Rad se boduje **IDSS bodovima** (blagovremenost, sadržaj, stručnost, efikasnost + ocjena direktora, najviše 1000).

- **Frontend:** jedna datoteka `index.html` (CSS, JavaScript i 3D scena su ugrađeni; bez vanjskih biblioteka, fontova i CDN-ova). Jedini vanjski resurs je logotip IDSS-a.
- **Backend:** Supabase (PostgreSQL + Auth). Sva pravila (validacija, rokovi, bodovi, ovlaštenja) izvršavaju se na serveru kroz `idss_*` funkcije.
- **Sav tekst u aplikaciji je na bosanskom jeziku (latinica).**

## Prijava
Prijava je isključivo e-poštom i lozinkom; veza sa serverom je ugrađena pri buildu. Probni (demo) režim i ručna postavka veze uklonjeni su 05.12.2026. (N-6), kao u aplikacijama Psiholog i Pedagoško vodstvo. Prikaz je prilagođen mobilnim uređajima, tabletima, laptopima i velikim ekranima.

## Školski kalendar
Ekran „Školski kalendar“ prikazuje sve datume školske godine za IDSS i IDSS predškolsku grupu (praznici, raspusti, događaji, projekti, važni datumi), s filterom po ustanovi i vrsti. Neradni su samo praznici: oni pomjeraju rokove predaje i dopune; raspusti i stručno usavršavanje ne pomjeraju (odluka direktora 05.12.2026.). Izvor i postupak: `../../kalendar/README.md`.

## Postavljanje Supabase-a (jednokratno)
1. Supabase Dashboard → **SQL Editor** → zalijepite i pokrenite sadržaj `supabase/ALL_001-005.sql` (ili datoteke 001–005 redom). Pokreće se kao vlasnik baze (`postgres`); skripte se mogu ponavljati.
   - Postojeća baza: samo `005_kalendar.sql` (školski kalendar 2026/2027 i praznici; samo dodaje podatke). Povrat: `drop function public.idss_kalendar(); drop table public.kalendar;` (praznici ostaju).
   - `ALL_001-005.sql` se ne uređuje ručno: `python supabase/sastavi.py`.
2. **Authentication → Users → Add user**: kreirajte račune za pedagoga i direktora (e-pošta + lozinka).
3. U SQL Editoru dodijelite uloge pokretanjem `lokalno/POSTAVI_PROFILE.sql` (sadrži stvarne podatke pedagoga; ne šaljite ga u Git). Zadnji argumenti funkcije `interno.dodaj_profil(email, ime, uloga, prvi_period, telefon)` su prvi mjesec izvještavanja i telefon. Račun bez profila nema pristup.
4. Praznici školske godine 2026/2027 upisuju se migracijom `005_kalendar.sql`. Pojedinačni dan: `insert into public.neradni_dani (datum, naziv) values ('GGGG-MM-DD', 'Naziv');`
5. Veza se ugrađuje pri buildu: `python build.py --url https://<ref>.supabase.co --kljuc <ANON_KLJUC> --produkcija --ai-email direktor@idss.ba`. **Nikad se ne ugrađuje `service_role` ključ.**
6. (Preporuka) U Auth postavkama isključite javnu registraciju (Sign-ups) — pristup imaju samo računi koje kreirate.

## QMS (ISO 9001:2015): QP 05 i QP 09
Za pedagoga su mjerodavne samo procedure **QP 05 Obuka** i **QP 09 Kreativni čas**. Izvještaj zato bilježi:
- za svaku održanu radionicu/obuku (za nastavnike, učenike, roditelje): da li je zavedena u zapis QP 05 (Evidencija obuke zaposlenih, QP 05.EO-02);
- kreativne časove: planirano (Plan održavanja, QP 09.PO-01), održano, te posjećeno i evidentirano na obrascu QP 09.PC-02 (uz obrazloženje odstupanja).
Direktor u pregledu vidi „X od Y radionica zavedeno u QP 05“ i broj održanih kreativnih časova. Napomena: prema QP 09 kreativne časove drže nastavnici, a pedagog ih planira, nadgleda i posjećuje.

## Proces izvještavanja
Pedagog kroz 10 koraka: rad sa učenicima, saradnja sa nastavnicima i roditeljima, radionice (za učenike, nastavnike, roditelje), stručno usavršavanje, rizici (prenose se iz mjeseca u mjesec dok nisu riješeni), preporuke direktoru, QMS i administracija, zaključak i plan, pregled i podnošenje. Nacrt se automatski sprema; podneseni izvještaj je nepromjenjiv. Rok je 5. u sljedećem mjesecu (ili prvi radni dan poslije), dopuna nakon vraćanja 3 radna dana.

## Bodovanje
Pravila su prikazana u aplikaciji („Kako se boduje“) i u `docs/DECISION_LOG.md`. Obračun radi server (`interno.bodovi`); JavaScript kopija služi samo za prikaz uživo, a paritet se provjerava testom.

## Provjere
Svi testovi rade nad **lokalnom** PostgreSQL bazom (`idss_test`, pravi se iznova) sa **sintetičkim** podacima; produkcija se ne dira.
Radi na Linuxu, macOS-u i Windowsu (Git Bash). Veza: `PSQL=<putanja do psql>`, `PGHOST`, `PGPORT`, `PGUSER`, `PGPASSWORD`.
```
bash tests/run.sh                        # SQL: 10_tok + 20_rizici, 40_napad, 60_kalendar (svaka grupa na svježoj bazi)
bash tests/reset.sh && node tests/30_paritet.mjs   # JS ↔ SQL paritet (503 slučaja)
python tests/45_paralelno.py             # istovremeni zahtjevi
node tests/50_ai_funkcija.mjs            # Edge funkcija ai-ocjena (lažni Gemini)
python tests/e2e/tok.py                  # preglednik (Playwright) nad lokalnom bazom: tok pedagog → direktor, kalendar, XSS, veličine ekrana
python tests/e2e/ai_sesija.py <X.html>   # AI kartica direktora (upute u zaglavlju datoteke)
```
`index.html` se ne uređuje ručno; sastavlja se iz `src/` naredbom iz koraka 5.
