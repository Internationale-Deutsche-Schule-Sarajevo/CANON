-- =====================================================================
-- IDSS Pedagoško vodstvo — 001 OSNOVA (shema, tabele, pomoćne funkcije)
-- Može se ponavljati (idempotentno). Pokreće se kao vlasnik baze.
-- =====================================================================
create schema if not exists lider;

-- ---------- Profili ----------
create table if not exists lider.profili (
  id            uuid primary key references auth.users(id) on delete restrict,
  ime           text not null check (char_length(btrim(ime)) between 2 and 120),
  uloga         text not null check (uloga in ('lider','direktor','admin')),
  aktivan       boolean not null default true,
  telefon       text check (telefon is null or char_length(btrim(telefon)) between 6 and 30),
  datum_pocetka date check (datum_pocetka is not null and datum_pocetka <= current_date + 366),
  kreiran       timestamptz not null default now()
);

-- ---------- Postavke ----------
create table if not exists lider.postavke (
  kljuc      text primary key,
  vrijednost jsonb not null,
  opis       text
);
insert into lider.postavke (kljuc, vrijednost, opis) values
  ('rok_dan_sljedeceg_mjeseca', '5',  'Kalendarski dan sljedećeg mjeseca do kojeg se podnosi izvještaj (DEC-05).'),
  ('rok_dopune_radnih_dana',    '3',  'Broj radnih dana za dopunu nakon vraćanja izvještaja (DEC-05).'),
  ('prag_zeleno',               '80', 'Procenat od kojeg je status zeleno (mandat §6.2).'),
  ('prag_zuto',                 '50', 'Donja granica žutog statusa; ispod je crveno.')
on conflict (kljuc) do nothing;

-- ---------- Neradni dani ----------
create table if not exists lider.neradni_dani (
  datum date primary key,
  naziv text not null check (char_length(btrim(naziv)) between 2 and 120)
);

-- Seed identican aplikaciji Pedagog (06_NERADNI_DANI.sql); subote i nedjelje se racunaju automatski.
insert into lider.neradni_dani (datum, naziv) values
  ('2026-11-25', 'Dan državnosti Bosne i Hercegovine'),
  ('2027-01-01', 'Nova godina')
on conflict (datum) do nothing;

-- ---------- Izvještaji ----------
create table if not exists lider.izvjestaji (
  id                 uuid primary key default gen_random_uuid(),
  autor_id           uuid not null references lider.profili(id),
  godina             int  not null check (godina between 2024 and 2100),
  mjesec             int  not null check (mjesec between 1 and 12),
  status             text not null default 'nacrt' check (status in ('nacrt','podnesen','vracen','odobren','zakljucan')),
  revizija           int  not null default 1,
  ciklus             int  not null default 0,
  sadrzaj            jsonb not null default '{}'::jsonb,
  posljednji_zahtjev uuid,
  rok_podnosenja     date not null,
  rok_dopune         date,
  podnesen_u         timestamptz,
  vracen_u           timestamptz,
  odobren_u          timestamptz,
  zakljucan_u        timestamptz,
  direktor_napomena  text check (direktor_napomena is null or char_length(btrim(direktor_napomena)) <= 2000),
  direktor_ocjena    int check (direktor_ocjena is null or direktor_ocjena between 0 and 10),
  na_vrijeme         boolean,
  kreiran            timestamptz not null default now(),
  azuriran           timestamptz not null default now(),
  unique (godina, mjesec)
);

create table if not exists lider.izvjestaj_snimci (
  id           uuid primary key default gen_random_uuid(),
  izvjestaj_id uuid not null references lider.izvjestaji(id) on delete cascade,
  ciklus       int  not null,
  sadrzaj      jsonb not null,
  snimio_id    uuid references lider.profili(id),
  snimljeno_u  timestamptz not null default now(),
  unique (izvjestaj_id, ciklus)
);

-- ---------- KPI ----------
create table if not exists lider.kpi_definicije (
  kod       text not null check (kod ~ '^[A-Z_]{3,60}$'),
  verzija   int  not null default 1,
  naziv     text not null check (char_length(btrim(naziv)) between 3 and 200),
  ustanova  text not null check (ustanova in ('IDSS','IMH','ZAJEDNICKO')),
  jedinica  text not null,
  cilj      text not null check (char_length(btrim(cilj)) between 1 and 300),
  formula   text not null check (char_length(btrim(formula)) between 3 and 500),
  izvor     text not null check (char_length(btrim(izvor)) between 3 and 300),
  aktivan   boolean not null default true,
  primary key (kod, ustanova)
);

create table if not exists lider.kpi_rezultati (
  id               uuid primary key default gen_random_uuid(),
  kod              text not null,
  ustanova         text not null check (ustanova in ('IDSS','IMH','ZAJEDNICKO')),
  godina           int  not null check (godina between 2024 and 2100),
  mjesec           int  not null check (mjesec between 1 and 12),
  stvarno          numeric(10,2) check (stvarno is null or stvarno >= 0),
  znak             text not null default 'OK' check (znak in ('OK','N/A','MISSING_DATA')),
  dokaz            text check (dokaz is null or char_length(btrim(dokaz)) <= 1000),
  razlog           text check (razlog is null or char_length(btrim(razlog)) <= 1000),
  korektivna_mjera text check (korektivna_mjera is null or char_length(btrim(korektivna_mjera)) <= 1000),
  odgovorna        text check (odgovorna is null or char_length(btrim(odgovorna)) <= 120),
  rok              date,
  kritican_propust boolean not null default false,
  autor_id         uuid references lider.profili(id),
  kreiran          timestamptz not null default now(),
  azuriran         timestamptz not null default now(),
  unique (kod, ustanova, godina, mjesec),
  foreign key (kod, ustanova) references lider.kpi_definicije(kod, ustanova) on delete restrict
);

-- ---------- Aktivnosti ----------
create table if not exists lider.aktivnosti (
  id        uuid primary key default gen_random_uuid(),
  autor_id  uuid not null references lider.profili(id),
  godina    int  not null check (godina between 2024 and 2100),
  mjesec    int  not null check (mjesec between 1 and 12),
  ustanova  text not null check (ustanova in ('IDSS','IMH','ZAJEDNICKO')),
  vrsta     text not null check (vrsta in ('OPAZANJE','KONSULTACIJA','PODRSKA','PREVENTIVA','RODITELJI','MENTORSTVO','ORIJENTACIJA','TRANZICIJA','POTENCIJALI','ADMINISTRACIJA','DRUGO')),
  planirano boolean not null default false,
  naslov    text not null check (char_length(btrim(naslov)) between 3 and 200),
  opis      text check (opis is null or char_length(btrim(opis)) <= 2000),
  datum     date,
  dokaz     text check (dokaz is null or char_length(btrim(dokaz)) <= 500),
  kpi_kod   text, -- kod KPI definicije s kojom se aktivnost povezuje (bez FK: par kod+ustanova)
  kreiran   timestamptz not null default now(),
  azuriran  timestamptz not null default now()
);

-- ---------- Mentorstvo ----------
create table if not exists lider.mentorske_sesije (
  id              uuid primary key default gen_random_uuid(),
  autor_id        uuid not null references lider.profili(id),
  osoba           text not null check (osoba in ('ADNANA_AGIC','AMINA_HRUSTEMOVIC')),
  ustanova        text not null check (ustanova in ('IDSS','IMH')),
  datum           date not null,
  trajanje_min    int  not null check (trajanje_min between 15 and 240),
  tema            text not null check (char_length(btrim(tema)) between 3 and 300),
  cilj            text check (cilj is null or char_length(btrim(cilj)) <= 1000),
  dogovoreni_koraci text check (dogovoreni_koraci is null or char_length(btrim(dogovoreni_koraci)) <= 1000),
  rok_koraka      date,
  naredni_termin  date,
  opazanja        text check (opazanja is null or char_length(btrim(opazanja)) <= 2000),
  kreiran         timestamptz not null default now(),
  azuriran        timestamptz not null default now()
);

-- ---------- Radionice ----------
create table if not exists lider.radionice (
  id           uuid primary key default gen_random_uuid(),
  autor_id     uuid not null references lider.profili(id),
  ustanova     text not null check (ustanova in ('IDSS','IMH','ZAJEDNICKO')),
  ciljna_grupa text not null check (ciljna_grupa in ('STRUCNO_OSOBLJE','RODITELJI','UCENICI_DJECA')),
  tema         text not null check (char_length(btrim(tema)) between 3 and 300),
  cilj         text check (cilj is null or char_length(btrim(cilj)) <= 500),
  datum        date not null,
  evaluacija   text check (evaluacija is null or char_length(btrim(evaluacija)) <= 1000),
  primjena     text check (primjena is null or char_length(btrim(primjena)) <= 1000),
  kreiran      timestamptz not null default now(),
  azuriran     timestamptz not null default now()
);

-- ---------- Potencijali ----------
create table if not exists lider.potencijali (
  id          uuid primary key default gen_random_uuid(),
  autor_id    uuid not null references lider.profili(id),
  ustanova    text not null check (ustanova in ('IDSS','IMH')),
  oznaka      text not null check (char_length(btrim(oznaka)) between 2 and 40), -- anonimizirana oznaka, ne ime
  domen       text not null check (char_length(btrim(domen)) between 3 and 120),
  izvori      text check (izvori is null or char_length(btrim(izvori)) <= 1000),
  glas_djeteta text check (glas_djeteta is null or char_length(btrim(glas_djeteta)) <= 1000),
  cilj        text not null check (char_length(btrim(cilj)) between 3 and 500),
  plan_obogacivanja text check (plan_obogacivanja is null or char_length(btrim(plan_obogacivanja)) <= 1000),
  odgovorna   text check (odgovorna is null or char_length(btrim(odgovorna)) <= 120),
  pocetak     date,
  pregled     date,
  status      text not null default 'UOCAVANJE' check (status in ('UOCAVANJE','PLAN_DOGOVOREN','PRIMJENA','PREGLAD_4_8','ZATVORENO_UZ_RAZLOG')),
  dobrobit    text check (dobrobit is null or char_length(btrim(dobrobit)) <= 500),
  kreiran     timestamptz not null default now(),
  azuriran    timestamptz not null default now()
);

-- ---------- Tranzicije ----------
create table if not exists lider.tranzicije (
  kod   text primary key check (kod in ('IMH_PREDSKOLSKA','PRED_SKOSKA_I_RAZRED','IX_SREDNJA')),
  naziv text not null unique
);
insert into lider.tranzicije (kod, naziv) values
  ('IMH_PREDSKOLSKA',    'IMH → IDSS predškolska grupa'),
  ('PRED_SKOSKA_I_RAZRED','IDSS predškolska grupa → I razred'),
  ('IX_SREDNJA',         'IDSS IX razred → srednja škola')
on conflict (kod) do nothing;

create table if not exists lider.tranzicije_koraci (
  id            uuid primary key default gen_random_uuid(),
  autor_id      uuid not null references lider.profili(id),
  tranzicija    text not null references lider.tranzicije(kod) on delete cascade,
  godina        int  not null check (godina between 2024 and 2100),
  naziv         text not null check (char_length(btrim(naziv)) between 3 and 200),
  datum_plan    date,
  datum_real    date,
  status        text not null default 'PLANIRANO' check (status in ('PLANIRANO','U_TOKU','REALIZOVANO','OTKAZANO_UZ_RAZLOG')),
  dokaz         text check (dokaz is null or char_length(btrim(dokaz)) <= 500),
  napomena      text check (napomena is null or char_length(btrim(napomena)) <= 1000),
  kreiran       timestamptz not null default now(),
  azuriran      timestamptz not null default now()
);

-- ---------- Preporuke ----------
create table if not exists lider.preporuke (
  id               uuid primary key default gen_random_uuid(),
  autor_id         uuid not null references lider.profili(id),
  ustanova         text not null check (ustanova in ('IDSS','IMH','ZAJEDNICKO')),
  oblast           text not null check (char_length(btrim(oblast)) between 3 and 120),
  izvor_fakat      text not null check (char_length(btrim(izvor_fakat)) between 3 and 2000),
  opis_potrebe     text not null check (char_length(btrim(opis_potrebe)) between 3 and 2000),
  prioritet        text not null check (prioritet in ('NIZAK','SREDNJI','VISOK')),
  mjera            text not null check (char_length(btrim(mjera)) between 3 and 2000),
  odgovorna        text not null check (char_length(btrim(odgovorna)) between 2 and 120),
  rok              date,
  status           text not null default 'OTVORENA' check (status in ('OTVORENA','U_TOKU','CEKA_ODLUKU','BLOKIRANA','ZAVRSENA_CEKA_PROVJERU','PROVJERENA_ZATVORENA','OTKAZANA_UZ_RAZLOG')),
  dokaz            text check (dokaz is null or char_length(btrim(dokaz)) <= 1000),
  razlog_statusa   text check (razlog_statusa is null or char_length(btrim(razlog_statusa)) <= 1000),
  datum_zatvaranja date,
  kreiran          timestamptz not null default now(),
  azuriran         timestamptz not null default now()
);

-- ---------- Rizici ----------
create table if not exists lider.rizici (
  id            uuid primary key default gen_random_uuid(),
  autor_id      uuid not null references lider.profili(id),
  ustanova      text not null check (ustanova in ('IDSS','IMH','ZAJEDNICKO')),
  kategorija    text not null check (kategorija in ('RUTINSKO','PRIORITETNO','HITNO','ZASTITA_DJETETA')),
  opis          text not null check (char_length(btrim(opis)) between 3 and 2000),
  datum_uocen   date not null default current_date,
  status        text not null default 'OTVOREN' check (status in ('OTVOREN','U_POSTUPANJU','RJESEN','ZATVOREN_UZ_RAZLOG')),
  odgovorna     text check (odgovorna is null or char_length(btrim(odgovorna)) <= 120),
  sljedeci_korak text check (sljedeci_korak is null or char_length(btrim(sljedeci_korak)) <= 1000),
  rok           date,
  protokol_ref  text check (protokol_ref is null or char_length(btrim(protokol_ref)) <= 300),
  kreiran       timestamptz not null default now(),
  azuriran      timestamptz not null default now()
);

-- ---------- Pregledi 30/90/180 ----------
create table if not exists lider.pregledi (
  id         uuid primary key default gen_random_uuid(),
  autor_id   uuid not null references lider.profili(id),
  vrsta      text not null check (vrsta in ('D30','D90','D180')),
  datum      date not null,
  obuhvat    text check (obuhvat is null or char_length(btrim(obuhvat)) <= 1000),
  procjena   text check (procjena is null or char_length(btrim(procjena)) <= 2000),
  rezultati  text check (rezultati is null or char_length(btrim(rezultati)) <= 2000),
  problemi   text check (problemi is null or char_length(btrim(problemi)) <= 2000),
  korekcije  text check (korekcije is null or char_length(btrim(korekcije)) <= 2000),
  odluke     text check (odluke is null or char_length(btrim(odluke)) <= 2000),
  sljedeci_ciljevi text check (sljedeci_ciljevi is null or char_length(btrim(sljedeci_ciljevi)) <= 1000),
  kreiran    timestamptz not null default now(),
  unique (vrsta)
);

-- ---------- Revizorski trag ----------
create table if not exists lider.revizorski_trag (
  id         bigserial primary key,
  vrijeme    timestamptz not null default now(),
  aktor_id   uuid references lider.profili(id),
  akcija     text not null check (char_length(btrim(akcija)) between 3 and 60),
  entitet    text not null check (char_length(btrim(entitet)) between 3 and 60),
  entitet_id text,
  sazetak    jsonb not null default '{}'::jsonb
);

-- ---------- Pomoćne funkcije (kalendarska logika) ----------
create or replace function lider.radi_dan(p_datum date)
returns boolean language sql stable as $$
  select extract(dow from p_datum) not in (0,6)
     and not exists (select 1 from lider.neradni_dani n where n.datum = p_datum)
$$;

create or replace function lider.rok_podnosenja(p_godina int, p_mjesec int)
returns date language plpgsql stable as $$
declare
  v_dan int;
  v_d date;
begin
  select coalesce((vrijednost #>> '{}')::int, 5) into v_dan from lider.postavke where kljuc = 'rok_dan_sljedeceg_mjeseca';
  v_d := make_date(p_godina, p_mjesec, 1) + interval '1 month' + (v_dan - 1) * interval '1 day';
  v_d := v_d::date;
  while not lider.radi_dan(v_d) loop
    v_d := v_d + 1;
  end loop;
  return v_d;
end $$;

create or replace function lider.dodaj_radne_dane(p_od date, p_broj int)
returns date language plpgsql stable as $$
declare
  v_d date := p_od;
  v_preostalo int := p_broj;
begin
  while v_preostalo > 0 loop
    v_d := v_d + 1;
    if lider.radi_dan(v_d) then v_preostalo := v_preostalo - 1; end if;
  end loop;
  return v_d;
end $$;

create or replace function lider.trenutna_uloga()
returns text language sql stable security definer set search_path = lider, public as $$
  select p.uloga from lider.profili p where p.id = auth.uid() and p.aktivan
$$;

-- ---------- Seed KPI definicija (verzija 1, DEC-07) ----------
insert into lider.kpi_definicije (kod, naziv, ustanova, jedinica, cilj, formula, izvor) values
  ('PLAN_RAZVOJA', 'Početni plan pedagoškog razvoja s najmanje četiri prioriteta', 'ZAJEDNICKO', 'da/ne', 'Do 30. dana mandata', 'Dokaz plana postoji (1/0)', 'Evidencija aktivnosti + dokaz'),
  ('OPAZANJA', 'Opažanja nastave / odgojno-obrazovnog rada', 'IDSS', 'broj/mjesec', '≥ 4 mjesečno', 'realizovano / 4 × 100', 'Registar aktivnosti (OPAZANJE)'),
  ('OPAZANJA', 'Opažanja odgojno-obrazovnog rada', 'IMH', 'broj/mjesec', '≥ 4 mjesečno', 'realizovano / 4 × 100', 'Registar aktivnosti (OPAZANJE)'),
  ('KONSULTACIJE', 'Konsultacije s nastavnicima', 'IDSS', 'broj/mjesec', '≥ 4 mjesečno', 'realizovano / 4 × 100', 'Registar aktivnosti (KONSULTACIJA)'),
  ('KONSULTACIJE', 'Konsultacije s odgajateljima', 'IMH', 'broj/mjesec', '≥ 4 mjesečno', 'realizovano / 4 × 100', 'Registar aktivnosti (KONSULTACIJA)'),
  ('MENTORSKE_SESIJE', 'Mentorske sesije', 'IDSS', 'broj/mjesec', '≥ 4 mjesečno', 'sesije / 4 × 100', 'Registar mentorskih sesija'),
  ('MENTORSKE_SESIJE', 'Mentorske sesije', 'IMH', 'broj/mjesec', '≥ 4 mjesečno', 'sesije / 4 × 100', 'Registar mentorskih sesija'),
  ('OPAZANJA_RADA_PEDAGOGA', 'Opažanja rada mentorirane osobe', 'IDSS', 'broj/mjesec', '≥ 2 mjesečno', 'realizovano / 2 × 100', 'Registar mentorskih sesija (opazanja)'),
  ('OPAZANJA_RADA_PEDAGOGA', 'Opažanja rada mentorirane osobe', 'IMH', 'broj/mjesec', '≥ 2 mjesečno', 'realizovano / 2 × 100', 'Registar mentorskih sesija (opazanja)'),
  ('PREVENTIVNE', 'Preventivne aktivnosti', 'IDSS', 'broj/mjesec', '≥ 1 mjesečno', 'realizovano / 1 × 100', 'Registar aktivnosti (PREVENTIVA)'),
  ('PREVENTIVNE', 'Preventivne i razvojne aktivnosti', 'IMH', 'broj/mjesec', '≥ 2 mjesečno', 'realizovano / 2 × 100', 'Registar aktivnosti (PREVENTIVA)'),
  ('RADIONICA_STRUCNO', 'Radionica za stručne radnike', 'IDSS', 'broj/mjesec', '≥ 1 mjesečno', 'realizovano / 1 × 100', 'Registar radionica'),
  ('RADIONICA_STRUCNO', 'Radionica za stručne radnike', 'IMH', 'broj/mjesec', '≥ 1 mjesečno', 'realizovano / 1 × 100', 'Registar radionica'),
  ('PREPORUKE_STATUS', 'Preporuke s dokumentovanim statusom', 'ZAJEDNICKO', '%', '≥ 80 %', 'sa statusom / sve otvorene × 100', 'Registar preporuka'),
  ('RODITELJSKE_KONSULTACIJE', 'Roditeljske konsultacije realizovane ili pravovremeno ponovo zakazane', 'IDSS', '%', '≥ 90 %', 'realizovane / zakazane × 100', 'Registar aktivnosti (RODITELJI)'),
  ('RODITELJSKE_KONSULTACIJE', 'Roditeljske konsultacije realizovane ili pravovremeno ponovo zakazane', 'IMH', '%', '≥ 90 %', 'realizovane / zakazane × 100', 'Registar aktivnosti (RODITELJI)'),
  ('IZVJESTAJ_NA_VRIJEME', 'Mjesečni izvještaj predat u roku', 'ZAJEDNICKO', 'da/ne', 'Da', 'na vrijeme / 1 × 100', 'Status izvještaja i rok_podnosenja')
on conflict (kod, ustanova) do nothing;

-- =====================================================================
-- IDSS Pedagoško vodstvo — 002 RPC (idss_pv_* funkcije)
-- Sve operacije klijenta idu kroz ove funkcije. Svaka provjerava
-- identitet i ulogu (lider.trenutna_uloga()). Odgovor: jsonb {ok, kod, poruka, ...}.
-- =====================================================================

create or replace function lider.idss_pv_profil()
returns jsonb language plpgsql stable security definer set search_path = lider, public as $$
declare
  v_rola text := lider.trenutna_uloga();
  v_p lider.profili%rowtype;
  v_postavke jsonb;
  v_kpi jsonb;
begin
  if v_rola is null then
    return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Račun nema profil ili nije aktivan.');
  end if;
  select * into v_p from lider.profili where id = auth.uid();
  select coalesce(jsonb_object_agg(kljuc, vrijednost), '{}'::jsonb) into v_postavke from lider.postavke;
  select coalesce(jsonb_agg(jsonb_build_object('kod', kod, 'ustanova', ustanova, 'naziv', naziv, 'jedinica', jedinica,
                                               'cilj', cilj, 'formula', formula, 'izvor', izvor) order by kod, ustanova), '[]'::jsonb)
    into v_kpi from lider.kpi_definicije where aktivan;
  return jsonb_build_object('ok', true, 'kod', 'U_REDU', 'poruka', '',
    'profil', jsonb_build_object('ime', v_p.ime, 'uloga', v_p.uloga, 'datum_pocetka', v_p.datum_pocetka),
    'postavke', v_postavke, 'kpi_definicije', v_kpi);
end $$;

-- ---------- Dashboard ----------
create or replace function lider.idss_pv_pocetna(p_godina int, p_mjesec int)
returns jsonb language plpgsql stable security definer set search_path = lider, public as $$
declare
  v_rola text := lider.trenutna_uloga();
  v_izv lider.izvjestaji%rowtype;
  v_rez jsonb;
begin
  if v_rola is null then
    return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Pristup nije dozvoljen.');
  end if;
  if p_godina is null or p_mjesec is null or p_mjesec not between 1 and 12 then
    return jsonb_build_object('ok', false, 'kod', 'PARAMETAR', 'poruka', 'Neispravan period.');
  end if;
  select * into v_izv from lider.izvjestaji where godina = p_godina and mjesec = p_mjesec;

  select jsonb_build_object(
    'izvjestaj', case when v_izv.id is null then null else jsonb_build_object(
      'status', v_izv.status, 'rok_podnosenja', v_izv.rok_podnosenja, 'rok_dopune', v_izv.rok_dopune,
      'na_vrijeme', v_izv.na_vrijeme, 'ciklus', v_izv.ciklus, 'revizija', v_izv.revizija,
      'direktor_napomena', v_izv.direktor_napomena) end,
    'aktivnosti', (select jsonb_build_object(
        'IDSS_plan', count(*) filter (where ustanova = 'IDSS' and planirano),
        'IDSS_real', count(*) filter (where ustanova = 'IDSS' and not planirano),
        'IMH_plan',  count(*) filter (where ustanova = 'IMH' and planirano),
        'IMH_real',  count(*) filter (where ustanova = 'IMH' and not planirano),
        'ZAJEDNICKO_real', count(*) filter (where ustanova = 'ZAJEDNICKO' and not planirano))
      from lider.aktivnosti a where a.godina = p_godina and a.mjesec = p_mjesec),
    'kpi', lider.idss_pv_obracun(p_godina, p_mjesec),
    'preporuke', (select jsonb_build_object(
        'otvorene', count(*) filter (where status in ('OTVORENA','U_TOKU','BLOKIRANA')),
        'ceka_odluku', count(*) filter (where status = 'CEKA_ODLUKU'),
        'istekao_rok', count(*) filter (where rok < current_date and status not in ('PROVJERENA_ZATVORENA','OTKAZANA_UZ_RAZLOG')))
      from lider.preporuke),
    'rizici', (select jsonb_build_object(
        'hitno', count(*) filter (where kategorija = 'HITNO' and status not in ('RJESEN','ZATVOREN_UZ_RAZLOG')),
        'zastita', count(*) filter (where kategorija = 'ZASTITA_DJETETA' and status not in ('RJESEN','ZATVOREN_UZ_RAZLOG')),
        'prioritetno', count(*) filter (where kategorija = 'PRIORITETNO' and status not in ('RJESEN','ZATVOREN_UZ_RAZLOG')))
      from lider.rizici),
    'rok_podnosenja', lider.rok_podnosenja(p_godina, p_mjesec),
    'pregledi', (select coalesce(jsonb_agg(jsonb_build_object('vrsta', vrsta, 'datum', datum) order by vrsta), '[]'::jsonb) from lider.pregledi),
    'datum_pocetka', (select datum_pocetka from lider.profili where id = auth.uid())
  ) into v_rez;

  return jsonb_build_object('ok', true, 'kod', 'U_REDU', 'poruka', '', 'podaci', v_rez);
end $$;

-- ---------- Izvještaj ----------
create or replace function lider.idss_pv_izvjestaj(p_godina int, p_mjesec int)
returns jsonb language plpgsql stable security definer set search_path = lider, public as $$
declare
  v_rola text := lider.trenutna_uloga();
  v_izv lider.izvjestaji%rowtype;
begin
  if v_rola is null then
    return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Pristup nije dozvoljen.');
  end if;
  if p_godina is null or p_mjesec is null or p_mjesec not between 1 and 12 then
    return jsonb_build_object('ok', false, 'kod', 'PARAMETAR', 'poruka', 'Neispravan period.');
  end if;
  select * into v_izv from lider.izvjestaji where godina = p_godina and mjesec = p_mjesec;
  return jsonb_build_object('ok', true, 'kod', 'U_REDU', 'poruka', '',
    'izvjestaj', case when v_izv.id is null then null else to_jsonb(v_izv) end,
    'snimci', case when v_izv.id is null then '[]'::jsonb else
      coalesce((select jsonb_agg(jsonb_build_object('ciklus', ciklus, 'snimljeno_u', snimljeno_u)
                    order by ciklus) from lider.izvjestaj_snimci where izvjestaj_id = v_izv.id), '[]'::jsonb) end,
    'aktivnosti', coalesce((select jsonb_agg(to_jsonb(a) order by a.kreiran) from lider.aktivnosti a
                    where a.godina = p_godina and a.mjesec = p_mjesec), '[]'::jsonb),
    'kpi', coalesce((select jsonb_agg(to_jsonb(k) order by k.kod, k.ustanova) from lider.kpi_rezultati k
                    where k.godina = p_godina and k.mjesec = p_mjesec), '[]'::jsonb));
end $$;

-- ---------- Nacrt ----------
create or replace function lider.idss_pv_spremi_nacrt(p_godina int, p_mjesec int, p_sadrzaj jsonb, p_revizija int, p_zahtjev uuid)
returns jsonb language plpgsql security definer set search_path = lider, public as $$
declare
  v_rola text := lider.trenutna_uloga();
  v_izv lider.izvjestaji%rowtype;
begin
  if v_rola is null then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Pristup nije dozvoljen.'); end if;
  if v_rola not in ('lider','admin') then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Samo lider uređuje nacrt.'); end if;
  if p_godina is null or p_mjesec is null or p_mjesec not between 1 and 12 then
    return jsonb_build_object('ok', false, 'kod', 'PARAMETAR', 'poruka', 'Neispravan period.'); end if;
  if p_sadrzaj is null or jsonb_typeof(p_sadrzaj) <> 'object' then
    return jsonb_build_object('ok', false, 'kod', 'PARAMETAR', 'poruka', 'Sadržaj nije ispravan.'); end if;

  select * into v_izv from lider.izvjestaji where godina = p_godina and mjesec = p_mjesec for update;
  if v_izv.id is null then
    insert into lider.izvjestaji (autor_id, godina, mjesec, status, sadrzaj, revizija, posljednji_zahtjev, rok_podnosenja)
    values (auth.uid(), p_godina, p_mjesec, 'nacrt', p_sadrzaj, 1, p_zahtjev, lider.rok_podnosenja(p_godina, p_mjesec))
    returning * into v_izv;
  else
    if v_izv.status not in ('nacrt','vracen') then
      return jsonb_build_object('ok', false, 'kod', 'ZAKLJUCANO', 'poruka', 'Izvještaj je predat i ne može se tiho mijenjati.');
    end if;
    if p_revizija is distinct from v_izv.revizija then
      return jsonb_build_object('ok', false, 'kod', 'ZASTARJELO', 'poruka', 'Nacrt je istovremeno izmijenjen. Osvježite stranicu i spojite izmjene.');
    end if;
    if p_zahtjev is not null and p_zahtjev = v_izv.posljednji_zahtjev then
      return jsonb_build_object('ok', true, 'kod', 'VEC_SAUVANO', 'poruka', 'Zahtjev je već obrađen.', 'revizija', v_izv.revizija);
    end if;
    update lider.izvjestaji set sadrzaj = p_sadrzaj, revizija = revizija + 1, posljednji_zahtjev = p_zahtjev,
           azuriran = now(), rok_dopune = case when v_izv.status = 'vracen' then v_izv.rok_dopune else null end
    where id = v_izv.id returning * into v_izv;
  end if;

  insert into lider.revizorski_trag (aktor_id, akcija, entitet, entitet_id, sazetak)
  values (auth.uid(), 'SPREMI_NACRT', 'izvjestaj', v_izv.id::text,
          jsonb_build_object('godina', p_godina, 'mjesec', p_mjesec, 'revizija', v_izv.revizija));
  return jsonb_build_object('ok', true, 'kod', 'U_REDU', 'poruka', 'Nacrt je sačuvan.', 'revizija', v_izv.revizija);
end $$;

-- ---------- Validacija predaje ----------
create or replace function lider.idss_pv_validiraj(p_sadrzaj jsonb)
returns jsonb language plpgsql stable security definer set search_path = lider, public as $$
declare
  v_polja text[] := '{}';
begin
  if coalesce(p_sadrzaj #>> '{B,sazetak}', '') = '' then v_polja := v_polja || 'B_sazetak'; end if;
  if coalesce(p_sadrzaj #>> '{N,opca_procjena}', '') = '' then v_polja := v_polja || 'N_opca_procjena'; end if;
  if coalesce(p_sadrzaj #>> '{N,fokus_narednog}', '') = '' then v_polja := v_polja || 'N_fokus_narednog'; end if;
  if jsonb_array_length(coalesce(p_sadrzaj #> '{E,harmonizacija}', '[]'::jsonb)) = 0 then
    v_polja := v_polja || 'E_harmonizacija'; end if;
  return jsonb_build_object('ok', jsonb_array_length(to_jsonb(v_polja)) = 0, 'polja', to_jsonb(v_polja));
end $$;

-- ---------- Podnošenje ----------
create or replace function lider.idss_pv_podnesi(p_godina int, p_mjesec int, p_revizija int, p_zahtjev uuid)
returns jsonb language plpgsql security definer set search_path = lider, public as $$
declare
  v_rola text := lider.trenutna_uloga();
  v_izv lider.izvjestaji%rowtype;
  v_valid jsonb;
begin
  if v_rola is null then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Pristup nije dozvoljen.'); end if;
  if v_rola not in ('lider','admin') then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Samo lider podnosi izvještaj.'); end if;

  select * into v_izv from lider.izvjestaji where godina = p_godina and mjesec = p_mjesec for update;
  if v_izv.id is null then return jsonb_build_object('ok', false, 'kod', 'NE_POSTOJI', 'poruka', 'Nacrt ne postoji.'); end if;
  if v_izv.status not in ('nacrt','vracen') then
    return jsonb_build_object('ok', false, 'kod', 'STATUS', 'poruka', 'Izvještaj nije u stanju za podnošenje.'); end if;
  if p_revizija is distinct from v_izv.revizija then
    return jsonb_build_object('ok', false, 'kod', 'ZASTARJELO', 'poruka', 'Sadržaj je promijenjen. Sačuvajte nacrt pa pokušajte ponovo.'); end if;
  if p_zahtjev is not null and p_zahtjev = v_izv.posljednji_zahtjev and v_izv.status = 'podnesen' then
    return jsonb_build_object('ok', true, 'kod', 'VEC_PODNESENO', 'poruka', 'Izvještaj je već podnesen.', 'ciklus', v_izv.ciklus); end if;

  v_valid := lider.idss_pv_validiraj(v_izv.sadrzaj);
  if not (v_valid #>> '{}ok')::boolean then
    return jsonb_build_object('ok', false, 'kod', 'VALIDACIJA', 'poruka', 'Obavezna polja nisu popunjena.', 'polja', v_valid #> '{polja}');
  end if;

  insert into lider.izvjestaj_snimci (izvjestaj_id, ciklus, sadrzaj, snimio_id)
  values (v_izv.id, v_izv.ciklus + 1, v_izv.sadrzaj, auth.uid());

  update lider.izvjestaji set status = 'podnesen', ciklus = ciklus + 1, podnesen_u = now(),
         posljednji_zahtjev = p_zahtjev, na_vrijeme = (current_date <= rok_podnosenja),
         rok_dopune = case when status = 'vracen' then null else rok_dopune end
  where id = v_izv.id returning * into v_izv;

  insert into lider.revizorski_trag (aktor_id, akcija, entitet, entitet_id, sazetak)
  values (auth.uid(), 'PODNESENO', 'izvjestaj', v_izv.id::text,
          jsonb_build_object('godina', p_godina, 'mjesec', p_mjesec, 'ciklus', v_izv.ciklus, 'na_vrijeme', v_izv.na_vrijeme));
  return jsonb_build_object('ok', true, 'kod', 'U_REDU', 'poruka', 'Izvještaj je podnesen.', 'ciklus', v_izv.ciklus, 'na_vrijeme', v_izv.na_vrijeme);
end $$;

-- ---------- Vraćanje (direktor) ----------
create or replace function lider.idss_pv_vrati(p_godina int, p_mjesec int, p_napomena text)
returns jsonb language plpgsql security definer set search_path = lider, public as $$
declare
  v_rola text := lider.trenutna_uloga();
  v_izv lider.izvjestaji%rowtype;
  v_dopuna int;
begin
  if v_rola is null then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Pristup nije dozvoljen.'); end if;
  if v_rola <> 'direktor' then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Samo direktor vraća izvještaj.'); end if;
  if p_napomena is null or char_length(btrim(p_napomena)) < 3 then
    return jsonb_build_object('ok', false, 'kod', 'PARAMETAR', 'poruka', 'Napomena o vraćanju je obavezna.'); end if;

  select * into v_izv from lider.izvjestaji where godina = p_godina and mjesec = p_mjesec for update;
  if v_izv.id is null or v_izv.status <> 'podnesen' then
    return jsonb_build_object('ok', false, 'kod', 'STATUS', 'poruka', 'Samo podnesen izvještaj se može vratiti.'); end if;

  select coalesce((vrijednost #>> '{}')::int, 3) into v_dopuna from lider.postavke where kljuc = 'rok_dopune_radnih_dana';
  update lider.izvjestaji set status = 'vracen', vracen_u = now(), direktor_napomena = btrim(p_napomena),
         rok_dopune = lider.dodaj_radne_dane(current_date, v_dopuna)
  where id = v_izv.id returning * into v_izv;

  insert into lider.revizorski_trag (aktor_id, akcija, entitet, entitet_id, sazetak)
  values (auth.uid(), 'VRACENO', 'izvjestaj', v_izv.id::text,
          jsonb_build_object('godina', p_godina, 'mjesec', p_mjesec, 'rok_dopune', v_izv.rok_dopune));
  return jsonb_build_object('ok', true, 'kod', 'U_REDU', 'poruka', 'Izvještaj je vraćen na doradu.', 'rok_dopune', v_izv.rok_dopune);
end $$;

-- ---------- Odobrenje (direktor) ----------
create or replace function lider.idss_pv_odobri(p_godina int, p_mjesec int, p_ocjena int)
returns jsonb language plpgsql security definer set search_path = lider, public as $$
declare
  v_rola text := lider.trenutna_uloga();
  v_izv lider.izvjestaji%rowtype;
begin
  if v_rola is null then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Pristup nije dozvoljen.'); end if;
  if v_rola <> 'direktor' then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Samo direktor odobrava izvještaj.'); end if;
  if p_ocjena is not null and p_ocjena not between 0 and 10 then
    return jsonb_build_object('ok', false, 'kod', 'PARAMETAR', 'poruka', 'Ocjena mora biti 0–10.'); end if;

  select * into v_izv from lider.izvjestaji where godina = p_godina and mjesec = p_mjesec for update;
  if v_izv.id is null or v_izv.status <> 'podnesen' then
    return jsonb_build_object('ok', false, 'kod', 'STATUS', 'poruka', 'Samo podnesen izvještaj se može odobriti.'); end if;

  update lider.izvjestaji set status = 'odobren', odobren_u = now(), direktor_ocjena = p_ocjena
  where id = v_izv.id returning * into v_izv;

  insert into lider.revizorski_trag (aktor_id, akcija, entitet, entitet_id, sazetak)
  values (auth.uid(), 'ODOBRENO', 'izvjestaj', v_izv.id::text,
          jsonb_build_object('godina', p_godina, 'mjesec', p_mjesec, 'ocjena', p_ocjena));
  return jsonb_build_object('ok', true, 'kod', 'U_REDU', 'poruka', 'Izvještaj je odobren.');
end $$;

-- ---------- Zaključavanje ----------
create or replace function lider.idss_pv_zakljucaj(p_godina int, p_mjesec int)
returns jsonb language plpgsql security definer set search_path = lider, public as $$
declare
  v_rola text := lider.trenutna_uloga();
  v_izv lider.izvjestaji%rowtype;
begin
  if v_rola is null then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Pristup nije dozvoljen.'); end if;
  if v_rola not in ('direktor','admin') then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Nemate pravo zaključavanja.'); end if;

  select * into v_izv from lider.izvjestaji where godina = p_godina and mjesec = p_mjesec for update;
  if v_izv.id is null or v_izv.status <> 'odobren' then
    return jsonb_build_object('ok', false, 'kod', 'STATUS', 'poruka', 'Samo odobren izvještaj se može zaključati.'); end if;

  update lider.izvjestaji set status = 'zakljucan', zakljucan_u = now() where id = v_izv.id returning * into v_izv;
  insert into lider.revizorski_trag (aktor_id, akcija, entitet, entitet_id, sazetak)
  values (auth.uid(), 'ZAKLJUCANO', 'izvjestaj', v_izv.id::text,
          jsonb_build_object('godina', p_godina, 'mjesec', p_mjesec));
  return jsonb_build_object('ok', true, 'kod', 'U_REDU', 'poruka', 'Period je zaključan.');
end $$;

-- ---------- Registar (whitelist čitanje) ----------
create or replace function lider.idss_pv_registar(p_tabela text, p_godina int, p_mjesec int)
returns jsonb language plpgsql stable security definer set search_path = lider, public as $$
declare
  v_rola text := lider.trenutna_uloga();
  v_god int := coalesce(p_godina, 2024);
  v_mj int := coalesce(p_mjesec, 1);
begin
  if v_rola is null then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Pristup nije dozvoljen.'); end if;
  case p_tabela
    when 'aktivnosti' then
      return jsonb_build_object('ok', true, 'podaci',
        coalesce((select jsonb_agg(to_jsonb(a) order by a.kreiran) from lider.aktivnosti a
                  where (p_godina is null or (a.godina = v_god and a.mjesec = v_mj))), '[]'::jsonb));
    when 'kpi_rezultati' then
      return jsonb_build_object('ok', true, 'podaci',
        coalesce((select jsonb_agg(to_jsonb(k) order by k.kod, k.ustanova) from lider.kpi_rezultati k
                  where (p_godina is null or (k.godina = v_god and k.mjesec = v_mj))), '[]'::jsonb));
    when 'mentorske_sesije' then
      return jsonb_build_object('ok', true, 'podaci',
        coalesce((select jsonb_agg(to_jsonb(s) order by s.datum desc) from lider.mentorske_sesije s), '[]'::jsonb));
    when 'radionice' then
      return jsonb_build_object('ok', true, 'podaci',
        coalesce((select jsonb_agg(to_jsonb(r) order by r.datum desc) from lider.radionice r), '[]'::jsonb));
    when 'potencijali' then
      return jsonb_build_object('ok', true, 'podaci',
        coalesce((select jsonb_agg(to_jsonb(p) order by p.kreiran desc) from lider.potencijali p), '[]'::jsonb));
    when 'tranzicije_koraci' then
      return jsonb_build_object('ok', true, 'podaci',
        coalesce((select jsonb_agg(to_jsonb(t) order by t.tranzicija, t.godina, t.kreiran) from lider.tranzicije_koraci t), '[]'::jsonb));
    when 'preporuke' then
      return jsonb_build_object('ok', true, 'podaci',
        coalesce((select jsonb_agg(to_jsonb(p) order by p.kreiran desc) from lider.preporuke p), '[]'::jsonb));
    when 'rizici' then
      return jsonb_build_object('ok', true, 'podaci',
        coalesce((select jsonb_agg(to_jsonb(r) order by r.datum_uocen desc) from lider.rizici r), '[]'::jsonb));
    when 'pregledi' then
      return jsonb_build_object('ok', true, 'podaci',
        coalesce((select jsonb_agg(to_jsonb(p) order by p.vrsta) from lider.pregledi p), '[]'::jsonb));
    else
      return jsonb_build_object('ok', false, 'kod', 'TABELA', 'poruka', 'Nepoznata tabela.');
  end case;
end $$;

-- ---------- Registar upis (whitelist + validacija) ----------
create or replace function lider.idss_pv_registar_upis(p_tabela text, p_podatak jsonb)
returns jsonb language plpgsql security definer set search_path = lider, public as $$
declare
  v_rola text := lider.trenutna_uloga();
  v_id uuid := nullif(p_podatak #>> '{id}', '');
  v_godina int := nullif(p_podatak #>> '{godina}', '')::int;
  v_mjesec int := nullif(p_podatak #>> '{mjesec}', '')::int;
  v_tekst text;
begin
  if v_rola is null then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Pristup nije dozvoljen.'); end if;
  if v_rola not in ('lider','admin') then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Samo lider unosi podatke.'); end if;
  if p_podatak is null or jsonb_typeof(p_podatak) <> 'object' then
    return jsonb_build_object('ok', false, 'kod', 'PARAMETAR', 'poruka', 'Podatak nije ispravan.'); end if;

  case p_tabela
    when 'aktivnosti' then
      if v_rola = 'admin' then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Admin ne unosi operativne podatke.'); end if;
      if v_godina is null or v_mjesec not between 1 and 12 then
        return jsonb_build_object('ok', false, 'kod', 'PARAMETAR', 'poruka', 'Godina i mjesec su obavezni.'); end if;
      v_tekst := coalesce(p_podatak #>> '{naslov}', '');
      if char_length(btrim(v_tekst)) < 3 then
        return jsonb_build_object('ok', false, 'kod', 'VALIDACIJA', 'poruka', 'Naslov je obavezan (najmanje 3 znaka).'); end if;
      if v_id is null then
        insert into lider.aktivnosti (autor_id, godina, mjesec, ustanova, vrsta, planirano, naslov, opis, datum, dokaz, kpi_kod)
        values (auth.uid(), v_godina, v_mjesec,
                coalesce(p_podatak #>> '{ustanova}', 'ZAJEDNICKO'),
                coalesce(p_podatak #>> '{vrsta}', 'DRUGO'),
                coalesce((p_podatak #>> '{planirano}')::boolean, false),
                btrim(v_tekst), nullif(p_podatak #>> '{opis}', ''), nullif(p_podatak #>> '{datum}', '')::date,
                nullif(p_podatak #>> '{dokaz}', ''), nullif(p_podatak #>> '{kpi_kod}', ''))
        returning aktivnosti.id into v_id;
      else
        update lider.aktivnosti set ustanova = coalesce(p_podatak #>> '{ustanova}', ustanova),
               vrsta = coalesce(p_podatak #>> '{vrsta}', vrsta),
               planirano = coalesce((p_podatak #>> '{planirano}')::boolean, planirano),
               naslov = btrim(v_tekst), opis = nullif(p_podatak #>> '{opis}', ''),
               datum = nullif(p_podatak #>> '{datum}', '')::date,
               dokaz = nullif(p_podatak #>> '{dokaz}', ''),
               kpi_kod = nullif(p_podatak #>> '{kpi_kod}', ''), azuriran = now()
        where id = v_id returning aktivnosti.id into v_id;
        if v_id is null then return jsonb_build_object('ok', false, 'kod', 'NE_POSTOJI', 'poruka', 'Zapis ne postoji.'); end if;
      end if;
    when 'kpi_rezultati' then
      if v_rola = 'admin' then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Admin ne unosi operativne podatke.'); end if;
      if v_godina is null or v_mjesec not between 1 and 12 or coalesce(p_podatak #>> '{kod}', '') = '' then
        return jsonb_build_object('ok', false, 'kod', 'PARAMETAR', 'poruka', 'KPI kod, godina i mjesec su obavezni.'); end if;
      insert into lider.kpi_rezultati (kod, ustanova, godina, mjesec, stvarno, znak, dokaz, razlog, korektivna_mjera, odgovorna, rok, kritican_propust, autor_id)
      values (p_podatak #>> '{kod}',
              coalesce(p_podatak #>> '{ustanova}', 'ZAJEDNICKO'), v_godina, v_mjesec,
              nullif(p_podatak #>> '{stvarno}', '')::numeric,
              coalesce(p_podatak #>> '{znak}', 'OK'),
              nullif(p_podatak #>> '{dokaz}', ''), nullif(p_podatak #>> '{razlog}', ''),
              nullif(p_podatak #>> '{korektivna_mjera}', ''), nullif(p_podatak #>> '{odgovorna}', ''),
              nullif(p_podatak #>> '{rok}', '')::date,
              coalesce((p_podatak #>> '{kritican_propust}')::boolean, false), auth.uid())
      on conflict (kod, ustanova, godina, mjesec) do update set
        stvarno = excluded.stvarno, znak = excluded.znak, dokaz = excluded.dokaz, razlog = excluded.razlog,
        korektivna_mjera = excluded.korektivna_mjera, odgovorna = excluded.odgovorna, rok = excluded.rok,
        kritican_propust = excluded.kritican_propust, azuriran = now()
      returning kpi_rezultati.id into v_id;
    when 'mentorske_sesije' then
      if v_rola = 'admin' then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Admin ne unosi operativne podatke.'); end if;
      if nullif(p_podatak #>> '{datum}', '')::date is null or coalesce(p_podatak #>> '{tema}', '') = ''
         or nullif(p_podatak #>> '{trajanje_min}', '')::int is null then
        return jsonb_build_object('ok', false, 'kod', 'VALIDACIJA', 'poruka', 'Datum, trajanje i tema su obavezni.'); end if;
      if v_id is null then
        insert into lider.mentorske_sesije (autor_id, osoba, ustanova, datum, trajanje_min, tema, cilj, dogovoreni_koraci, rok_koraka, naredni_termin, opazanja)
        values (auth.uid(), coalesce(p_podatak #>> '{osoba}', 'ADNANA_AGIC'),
                coalesce(p_podatak #>> '{ustanova}', 'IDSS'),
                (p_podatak #>> '{datum}')::date,
                (p_podatak #>> '{trajanje_min}')::int,
                btrim(p_podatak #>> '{tema}'), nullif(p_podatak #>> '{cilj}', ''),
                nullif(p_podatak #>> '{dogovoreni_koraci}', ''), nullif(p_podatak #>> '{rok_koraka}', '')::date,
                nullif(p_podatak #>> '{naredni_termin}', '')::date, nullif(p_podatak #>> '{opazanja}', ''))
        returning mentorske_sesije.id into v_id;
      else
        update lider.mentorske_sesije set osoba = coalesce(p_podatak #>> '{osoba}', osoba),
               ustanova = coalesce(p_podatak #>> '{ustanova}', ustanova),
               datum = (p_podatak #>> '{datum}')::date,
               trajanje_min = (p_podatak #>> '{trajanje_min}')::int,
               tema = btrim(p_podatak #>> '{tema}'), cilj = nullif(p_podatak #>> '{cilj}', ''),
               dogovoreni_koraci = nullif(p_podatak #>> '{dogovoreni_koraci}', ''),
               rok_koraka = nullif(p_podatak #>> '{rok_koraka}', '')::date,
               naredni_termin = nullif(p_podatak #>> '{naredni_termin}', '')::date,
               opazanja = nullif(p_podatak #>> '{opazanja}', ''), azuriran = now()
        where id = v_id returning mentorske_sesije.id into v_id;
        if v_id is null then return jsonb_build_object('ok', false, 'kod', 'NE_POSTOJI', 'poruka', 'Zapis ne postoji.'); end if;
      end if;
    when 'radionice' then
      if v_rola = 'admin' then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Admin ne unosi operativne podatke.'); end if;
      if nullif(p_podatak #>> '{datum}', '')::date is null or coalesce(p_podatak #>> '{tema}', '') = '' then
        return jsonb_build_object('ok', false, 'kod', 'VALIDACIJA', 'poruka', 'Datum i tema su obavezni.'); end if;
      if v_id is null then
        insert into lider.radionice (autor_id, ustanova, ciljna_grupa, tema, cilj, datum, evaluacija, primjena)
        values (auth.uid(), coalesce(p_podatak #>> '{ustanova}', 'ZAJEDNICKO'),
                coalesce(p_podatak #>> '{ciljna_grupa}', 'STRUCNO_OSOBLJE'),
                btrim(p_podatak #>> '{tema}'), nullif(p_podatak #>> '{cilj}', ''),
                (p_podatak #>> '{datum}')::date,
                nullif(p_podatak #>> '{evaluacija}', ''), nullif(p_podatak #>> '{primjena}', ''))
        returning radionice.id into v_id;
      else
        update lider.radionice set ustanova = coalesce(p_podatak #>> '{ustanova}', ustanova),
               ciljna_grupa = coalesce(p_podatak #>> '{ciljna_grupa}', ciljna_grupa),
               tema = btrim(p_podatak #>> '{tema}'), cilj = nullif(p_podatak #>> '{cilj}', ''),
               datum = (p_podatak #>> '{datum}')::date,
               evaluacija = nullif(p_podatak #>> '{evaluacija}', ''),
               primjena = nullif(p_podatak #>> '{primjena}', ''), azuriran = now()
        where id = v_id returning radionice.id into v_id;
        if v_id is null then return jsonb_build_object('ok', false, 'kod', 'NE_POSTOJI', 'poruka', 'Zapis ne postoji.'); end if;
      end if;
    when 'potencijali' then
      if v_rola = 'admin' then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Admin ne unosi operativne podatke.'); end if;
      if coalesce(p_podatak #>> '{oznaka}', '') = '' or coalesce(p_podatak #>> '{domen}', '') = ''
         or coalesce(p_podatak #>> '{cilj}', '') = '' then
        return jsonb_build_object('ok', false, 'kod', 'VALIDACIJA', 'poruka', 'Anonimizirana oznaka, domen i cilj su obavezni.'); end if;
      if v_id is null then
        insert into lider.potencijali (autor_id, ustanova, oznaka, domen, izvori, glas_djeteta, cilj, plan_obogacivanja, odgovorna, pocetak, pregled, status, dobrobit)
        values (auth.uid(), coalesce(p_podatak #>> '{ustanova}', 'IDSS'),
                btrim(p_podatak #>> '{oznaka}'), btrim(p_podatak #>> '{domen}'),
                nullif(p_podatak #>> '{izvori}', ''), nullif(p_podatak #>> '{glas_djeteta}', ''),
                btrim(p_podatak #>> '{cilj}'), nullif(p_podatak #>> '{plan_obogacivanja}', ''),
                nullif(p_podatak #>> '{odgovorna}', ''), nullif(p_podatak #>> '{pocetak}', '')::date,
                nullif(p_podatak #>> '{pregled}', '')::date,
                coalesce(p_podatak #>> '{status}', 'UOCAVANJE'), nullif(p_podatak #>> '{dobrobit}', ''))
        returning potencijali.id into v_id;
      else
        update lider.potencijali set ustanova = coalesce(p_podatak #>> '{ustanova}', ustanova),
               oznaka = btrim(p_podatak #>> '{oznaka}'), domen = btrim(p_podatak #>> '{domen}'),
               izvori = nullif(p_podatak #>> '{izvori}', ''), glas_djeteta = nullif(p_podatak #>> '{glas_djeteta}', ''),
               cilj = btrim(p_podatak #>> '{cilj}'), plan_obogacivanja = nullif(p_podatak #>> '{plan_obogacivanja}', ''),
               odgovorna = nullif(p_podatak #>> '{odgovorna}', ''),
               pocetak = nullif(p_podatak #>> '{pocetak}', '')::date,
               pregled = nullif(p_podatak #>> '{pregled}', '')::date,
               status = coalesce(p_podatak #>> '{status}', status),
               dobrobit = nullif(p_podatak #>> '{dobrobit}', ''), azuriran = now()
        where id = v_id returning potencijali.id into v_id;
        if v_id is null then return jsonb_build_object('ok', false, 'kod', 'NE_POSTOJI', 'poruka', 'Zapis ne postoji.'); end if;
      end if;
    when 'tranzicije_koraci' then
      if v_rola = 'admin' then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Admin ne unosi operativne podatke.'); end if;
      if coalesce(p_podatak #>> '{tranzicija}', '') = '' or coalesce(p_podatak #>> '{naziv}', '') = ''
         or v_godina is null then
        return jsonb_build_object('ok', false, 'kod', 'VALIDACIJA', 'poruka', 'Tranzicija, naziv i godina su obavezni.'); end if;
      if v_id is null then
        insert into lider.tranzicije_koraci (autor_id, tranzicija, godina, naziv, datum_plan, datum_real, status, dokaz, napomena)
        values (auth.uid(), p_podatak #>> '{tranzicija}', v_godina, btrim(p_podatak #>> '{naziv}'),
                nullif(p_podatak #>> '{datum_plan}', '')::date, nullif(p_podatak #>> '{datum_real}', '')::date,
                coalesce(p_podatak #>> '{status}', 'PLANIRANO'), nullif(p_podatak #>> '{dokaz}', ''),
                nullif(p_podatak #>> '{napomena}', ''))
        returning tranzicije_koraci.id into v_id;
      else
        update lider.tranzicije_koraci set tranzicija = coalesce(p_podatak #>> '{tranzicija}', tranzicija),
               godina = v_godina, naziv = btrim(p_podatak #>> '{naziv}'),
               datum_plan = nullif(p_podatak #>> '{datum_plan}', '')::date,
               datum_real = nullif(p_podatak #>> '{datum_real}', '')::date,
               status = coalesce(p_podatak #>> '{status}', status),
               dokaz = nullif(p_podatak #>> '{dokaz}', ''), napomena = nullif(p_podatak #>> '{napomena}', ''), azuriran = now()
        where id = v_id returning tranzicije_koraci.id into v_id;
        if v_id is null then return jsonb_build_object('ok', false, 'kod', 'NE_POSTOJI', 'poruka', 'Zapis ne postoji.'); end if;
      end if;
    when 'preporuke' then
      if v_rola = 'admin' then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Admin ne unosi operativne podatke.'); end if;
      if coalesce(p_podatak #>> '{oblast}', '') = '' or coalesce(p_podatak #>> '{izvor_fakat}', '') = ''
         or coalesce(p_podatak #>> '{opis_potrebe}', '') = '' or coalesce(p_podatak #>> '{mjera}', '') = ''
         or coalesce(p_podatak #>> '{odgovorna}', '') = '' then
        return jsonb_build_object('ok', false, 'kod', 'VALIDACIJA', 'poruka', 'Oblast, činjenica, potreba, mjera i odgovorna osoba su obavezni.'); end if;
      if v_id is null then
        insert into lider.preporuke (autor_id, ustanova, oblast, izvor_fakat, opis_potrebe, prioritet, mjera, odgovorna, rok, status, dokaz, razlog_statusa, datum_zatvaranja)
        values (auth.uid(), coalesce(p_podatak #>> '{ustanova}', 'ZAJEDNICKO'),
                btrim(p_podatak #>> '{oblast}'), btrim(p_podatak #>> '{izvor_fakat}'),
                btrim(p_podatak #>> '{opis_potrebe}'), coalesce(p_podatak #>> '{prioritet}', 'SREDNJI'),
                btrim(p_podatak #>> '{mjera}'), btrim(p_podatak #>> '{odgovorna}'),
                nullif(p_podatak #>> '{rok}', '')::date, coalesce(p_podatak #>> '{status}', 'OTVORENA'),
                nullif(p_podatak #>> '{dokaz}', ''), nullif(p_podatak #>> '{razlog_statusa}', ''),
                nullif(p_podatak #>> '{datum_zatvaranja}', '')::date)
        returning preporuke.id into v_id;
      else
        update lider.preporuke set ustanova = coalesce(p_podatak #>> '{ustanova}', ustanova),
               oblast = btrim(p_podatak #>> '{oblast}'), izvor_fakat = btrim(p_podatak #>> '{izvor_fakat}'),
               opis_potrebe = btrim(p_podatak #>> '{opis_potrebe}'),
               prioritet = coalesce(p_podatak #>> '{prioritet}', prioritet),
               mjera = btrim(p_podatak #>> '{mjera}'), odgovorna = btrim(p_podatak #>> '{odgovorna}'),
               rok = nullif(p_podatak #>> '{rok}', '')::date,
               status = coalesce(p_podatak #>> '{status}', status),
               dokaz = nullif(p_podatak #>> '{dokaz}', ''),
               razlog_statusa = nullif(p_podatak #>> '{razlog_statusa}', ''),
               datum_zatvaranja = nullif(p_podatak #>> '{datum_zatvaranja}', '')::date, azuriran = now()
        where id = v_id returning preporuke.id into v_id;
        if v_id is null then return jsonb_build_object('ok', false, 'kod', 'NE_POSTOJI', 'poruka', 'Zapis ne postoji.'); end if;
      end if;
    when 'rizici' then
      if v_rola = 'admin' then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Admin ne unosi operativne podatke.'); end if;
      if coalesce(p_podatak #>> '{opis}', '') = '' then
        return jsonb_build_object('ok', false, 'kod', 'VALIDACIJA', 'poruka', 'Opis rizika je obavezan.'); end if;
      if v_id is null then
        insert into lider.rizici (autor_id, ustanova, kategorija, opis, datum_uocen, status, odgovorna, sljedeci_korak, rok, protokol_ref)
        values (auth.uid(), coalesce(p_podatak #>> '{ustanova}', 'ZAJEDNICKO'),
                coalesce(p_podatak #>> '{kategorija}', 'PRIORITETNO'), btrim(p_podatak #>> '{opis}'),
                coalesce(nullif(p_podatak #>> '{datum_uocen}', '')::date, current_date),
                coalesce(p_podatak #>> '{status}', 'OTVOREN'), nullif(p_podatak #>> '{odgovorna}', ''),
                nullif(p_podatak #>> '{sljedeci_korak}', ''), nullif(p_podatak #>> '{rok}', '')::date,
                nullif(p_podatak #>> '{protokol_ref}', ''))
        returning rizici.id into v_id;
      else
        update lider.rizici set ustanova = coalesce(p_podatak #>> '{ustanova}', ustanova),
               kategorija = coalesce(p_podatak #>> '{kategorija}', kategorija),
               opis = btrim(p_podatak #>> '{opis}'),
               datum_uocen = coalesce(nullif(p_podatak #>> '{datum_uocen}', '')::date, datum_uocen),
               status = coalesce(p_podatak #>> '{status}', status),
               odgovorna = nullif(p_podatak #>> '{odgovorna}', ''),
               sljedeci_korak = nullif(p_podatak #>> '{sljedeci_korak}', ''),
               rok = nullif(p_podatak #>> '{rok}', '')::date,
               protokol_ref = nullif(p_podatak #>> '{protokol_ref}', ''), azuriran = now()
        where id = v_id returning rizici.id into v_id;
        if v_id is null then return jsonb_build_object('ok', false, 'kod', 'NE_POSTOJI', 'poruka', 'Zapis ne postoji.'); end if;
      end if;
    when 'pregledi' then
      if v_rola = 'admin' then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Admin ne unosi operativne podatke.'); end if;
      if nullif(p_podatak #>> '{datum}', '')::date is null or coalesce(p_podatak #>> '{vrsta}', '') = '' then
        return jsonb_build_object('ok', false, 'kod', 'VALIDACIJA', 'poruka', 'Vrsta i datum pregleda su obavezni.'); end if;
      insert into lider.pregledi (autor_id, vrsta, datum, obuhvat, procjena, rezultati, problemi, korekcije, odluke, sljedeci_ciljevi)
      values (auth.uid(), p_podatak #>> '{vrsta}', (p_podatak #>> '{datum}')::date,
              nullif(p_podatak #>> '{obuhvat}', ''), nullif(p_podatak #>> '{procjena}', ''),
              nullif(p_podatak #>> '{rezultati}', ''), nullif(p_podatak #>> '{problemi}', ''),
              nullif(p_podatak #>> '{korekcije}', ''), nullif(p_podatak #>> '{odluke}', ''),
              nullif(p_podatak #>> '{sljedeci_ciljevi}', ''))
      on conflict (vrsta) do update set datum = excluded.datum, obuhvat = excluded.obuhvat,
        procjena = excluded.procjena, rezultati = excluded.rezultati, problemi = excluded.problemi,
        korekcije = excluded.korekcije, odluke = excluded.odluke, sljedeci_ciljevi = excluded.sljedeci_ciljevi
      returning pregledi.id into v_id;
    else
      return jsonb_build_object('ok', false, 'kod', 'TABELA', 'poruka', 'Nepoznata tabela.');
  end case;

  insert into lider.revizorski_trag (aktor_id, akcija, entitet, entitet_id, sazetak)
  values (auth.uid(), 'UPIS', p_tabela, v_id::text,
          jsonb_build_object('id', v_id, 'godina', v_godina, 'mjesec', v_mjesec));
  return jsonb_build_object('ok', true, 'kod', 'U_REDU', 'poruka', 'Zapis je sačuvan.', 'id', v_id);
end $$;

-- ---------- Kontrolisano brisanje (DEC-19) ----------
create or replace function lider.idss_pv_registar_brisi(p_tabela text, p_id uuid, p_razlog text)
returns jsonb language plpgsql security definer set search_path = lider, public as $$
declare
  v_rola text := lider.trenutna_uloga();
begin
  if v_rola is null then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Pristup nije dozvoljen.'); end if;
  if v_rola <> 'lider' then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Samo lider briše zapise.'); end if;
  if p_razlog is null or char_length(btrim(p_razlog)) < 3 then
    return jsonb_build_object('ok', false, 'kod', 'PARAMETAR', 'poruka', 'Razlog brisanja je obavezan.'); end if;
  case p_tabela
    when 'aktivnosti' then delete from lider.aktivnosti where id = p_id and autor_id = auth.uid();
    when 'mentorske_sesije' then delete from lider.mentorske_sesije where id = p_id and autor_id = auth.uid();
    when 'radionice' then delete from lider.radionice where id = p_id and autor_id = auth.uid();
    when 'potencijali' then delete from lider.potencijali where id = p_id and autor_id = auth.uid();
    when 'tranzicije_koraci' then delete from lider.tranzicije_koraci where id = p_id and autor_id = auth.uid();
    when 'kpi_rezultati' then delete from lider.kpi_rezultati where id = p_id;
    else return jsonb_build_object('ok', false, 'kod', 'TABELA', 'poruka', 'Brisanje nije dozvoljeno za ovu tabelu.');
  end case;
  if not found then
    return jsonb_build_object('ok', false, 'kod', 'NE_POSTOJI', 'poruka', 'Zapis ne postoji ili nije vaš.');
  end if;
  insert into lider.revizorski_trag (aktor_id, akcija, entitet, entitet_id, sazetak)
  values (auth.uid(), 'BRISANJE', p_tabela, p_id::text, jsonb_build_object('razlog', btrim(p_razlog)));
  return jsonb_build_object('ok', true, 'kod', 'U_REDU', 'poruka', 'Zapis je obrisan (evidentirano u revizorskom tragu).');
end $$;

-- ---------- Obračun KPI (jedini izvor istine za pragove) ----------
create or replace function lider.idss_pv_obracun(p_godina int, p_mjesec int)
returns jsonb language plpgsql stable security definer set search_path = lider, public as $$
declare
  v_prag_zeleno int := 80;
  v_prag_zuto int := 50;
  v_kritican boolean := false;
  v_rez jsonb;
begin
  select coalesce((vrijednost #>> '{}')::int, 80) into v_prag_zeleno from lider.postavke where kljuc = 'prag_zeleno';
  select coalesce((vrijednost #>> '{}')::int, 50) into v_prag_zuto from lider.postavke where kljuc = 'prag_zuto';

  select coalesce(jsonb_agg(d order by d.kod, d.ustanova), '[]'::jsonb)
  into v_rez
  from (
    select k.kod, k.ustanova, k.stvarno, k.znak, k.kritican_propust, d.cilj,
      case
        when k.znak <> 'OK' or k.stvarno is null then null
        when d.jedinica like '%da/ne%' then (case when k.stvarno >= 1 then 100.0 else 0 end)
        when d.cilj like '≥ %' and d.cilj like '%/mjesec' then least(100.0, k.stvarno / nullif(regexp_replace(d.cilj, '[^0-9]', '', 'g')::numeric, 0) * 100)
        when d.cilj like '≥ %' then least(100.0, k.stvarno)
        else null
      end as procent,
      case when k.znak <> 'OK' or k.stvarno is null then null
        when d.jedinica like '%da/ne%' then 1.0
        when d.cilj like '≥ %' and d.cilj like '%/mjesec' then nullif(regexp_replace(d.cilj, '[^0-9]', '', 'g')::numeric, 0)
        when d.cilj like '≥ %' then 100.0
        else null end as nazivnik
    from lider.kpi_definicije d
    join lider.kpi_rezultati k on k.kod = d.kod and k.ustanova = d.ustanova
    where d.aktivan and k.godina = p_godina and k.mjesec = p_mjesec
  ) d;

  if exists (select 1 from lider.kpi_rezultati where godina = p_godina and mjesec = p_mjesec and kritican_propust) then
    v_kritican := true;
  end if;

  return jsonb_build_object(
    'stavke', coalesce((select jsonb_agg(jsonb_build_object(
                'kod', kod, 'ustanova', ustanova, 'cilj', cilj, 'stvarno', stvarno, 'znak', znak,
                'procent', procent, 'nazivnik', nazivnik, 'kritican_propust', kritican_propust) order by kod, ustanova)
              from jsonb_to_recordset(coalesce(v_rez, '[]'::jsonb))
                as x(kod text, ustanova text, stvarno numeric, znak text, kritican_propust boolean, cilj text, procent numeric, nazivnik numeric)), '[]'::jsonb),
    'ukupno', (select case when sum(nazivnik) is null or sum(nazivnik) = 0 then null
                    else round(sum(procent) / sum(nazivnik) * 100) end
              from jsonb_to_recordset(coalesce(v_rez, '[]'::jsonb))
                as x(kod text, ustanova text, stvarno numeric, znak text, kritican_propust boolean, cilj text, procent numeric, nazivnik numeric)),
    'kritican_propust', v_kritican,
    'prag_zeleno', v_prag_zeleno, 'prag_zuto', v_prag_zuto
  );
end $$;

-- ---------- Setup (samo vlasnik baze) ----------
create or replace function lider.idss_pv_dodaj_profil(p_email text, p_ime text, p_uloga text, p_datum_pocetka date)
returns jsonb language plpgsql security definer set search_path = lider, public as $$
declare
  v_id uuid;
begin
  if current_user not in ('postgres','supabase_admin') then
    return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Samo vlasnik baze dodaje profile.');
  end if;
  if p_uloga not in ('lider','direktor','admin') then
    return jsonb_build_object('ok', false, 'kod', 'PARAMETAR', 'poruka', 'Nepoznata uloga.');
  end if;
  select id into v_id from auth.users where lower(email) = lower(p_email);
  if v_id is null then
    return jsonb_build_object('ok', false, 'kod', 'NE_POSTOJI', 'poruka', 'Korisnik ne postoji u Supabase Auth (Authentication → Users).');
  end if;
  insert into lider.profili (id, ime, uloga, datum_pocetka) values (v_id, btrim(p_ime), p_uloga, p_datum_pocetka)
    on conflict (id) do update set ime = excluded.ime, uloga = excluded.uloga,
      datum_pocetka = excluded.datum_pocetka, aktivan = true;
  insert into lider.revizorski_trag (aktor_id, akcija, entitet, entitet_id, sazetak)
  values (auth.uid(), 'PROFIL_UPIS', 'profil', v_id::text, jsonb_build_object('uloga', p_uloga));
  return jsonb_build_object('ok', true, 'kod', 'U_REDU', 'poruka', 'Profil je sačuvan.');
end $$;

-- =====================================================================
-- IDSS Pedagoško vodstvo — 003 SIGURNOST
-- Klijent NEMA direktan pristup tabelama: sve ide kroz idss_pv_* funkcije.
-- =====================================================================

revoke all on schema lider from public;
revoke all on schema lider from anon;
revoke all on schema lider from authenticated;

revoke all on all tables in schema lider from anon, authenticated;
revoke all on all sequences in schema lider from anon, authenticated;
revoke all on all functions in schema lider from anon, authenticated;

-- RLS kao dodatna linija odbrane (pristup ionako ide kroz SECURITY DEFINER funkcije)
alter table lider.profili          enable row level security;
alter table lider.postavke         enable row level security;
alter table lider.neradni_dani     enable row level security;
alter table lider.izvjestaji       enable row level security;
alter table lider.izvjestaj_snimci enable row level security;
alter table lider.kpi_definicije   enable row level security;
alter table lider.kpi_rezultati    enable row level security;
alter table lider.aktivnosti       enable row level security;
alter table lider.mentorske_sesije enable row level security;
alter table lider.radionice        enable row level security;
alter table lider.potencijali      enable row level security;
alter table lider.tranzicije       enable row level security;
alter table lider.tranzicije_koraci enable row level security;
alter table lider.preporuke        enable row level security;
alter table lider.rizici           enable row level security;
alter table lider.pregledi         enable row level security;
alter table lider.revizorski_trag  enable row level security;

-- Izvršavanje samo za prijavljene korisnike s profilom (funkcija sama odbija bez profila)
grant usage on schema lider to authenticated;
grant execute on function
  lider.idss_pv_profil(), lider.idss_pv_pocetna(int,int), lider.idss_pv_izvjestaj(int,int),
  lider.idss_pv_spremi_nacrt(int,int,jsonb,int,uuid), lider.idss_pv_podnesi(int,int,int,uuid),
  lider.idss_pv_vrati(int,int,text), lider.idss_pv_odobri(int,int,int), lider.idss_pv_zakljucaj(int,int),
  lider.idss_pv_registar(text,int,int), lider.idss_pv_registar_upis(text,jsonb),
  lider.idss_pv_registar_brisi(text,uuid,text), lider.idss_pv_obracun(int,int)
to authenticated;

revoke execute on function lider.idss_pv_dodaj_profil(text,text,text,date) from public, anon, authenticated;

-- =====================================================================
-- IDSS Pedagoško vodstvo — 004 javni RPC ulazi (obrazac Psiholog)
--
-- PostgREST pretražuje samo izložene šeme; Psiholog rješava ovo tako što
-- drži RPC ulazne tačke u `public` (npr. public.idss_psih_profil), dok su
-- tablice i interna logika zaključani u privatnoj šemi (psih / ovdje lider).
-- Ove delegacijske funkcije uspostavljaju isti obrazac i uklanjaju bilo
-- kakvu ovisnost o "Exposed schemas" podešavanju.
--
-- * `security invoker` (podrazumijevano): pozivalac mora imati EXECUTE na
--   unutrašnjoj lider.* funkciji (dijeljeno u 003_sigurnost.sql) i JWT
--   (auth.uid()) ostaje identitet pozivaoca — unutrašnje funkcije same
--   provjeravaju ulogu.
-- * anon nema EXECUTE (revoked ispod i u 003) → prijava je obavezna.
-- * idss_pv_dodaj_profil SE NAMJERNO NE OBAVJA: to je setup funkcija sa
--   provjerom current_user; izvršava se isključivo iz SQL Editora.
-- =====================================================================

-- ---------- Čitanje (stable) ----------
create or replace function public.idss_pv_profil()
returns jsonb language sql stable set search_path = '' as
$$ select lider.idss_pv_profil(); $$;

create or replace function public.idss_pv_pocetna(p_godina int, p_mjesec int)
returns jsonb language sql stable set search_path = '' as
$$ select lider.idss_pv_pocetna(p_godina, p_mjesec); $$;

create or replace function public.idss_pv_izvjestaj(p_godina int, p_mjesec int)
returns jsonb language sql stable set search_path = '' as
$$ select lider.idss_pv_izvjestaj(p_godina, p_mjesec); $$;

create or replace function public.idss_pv_registar(p_tabela text, p_godina int, p_mjesec int)
returns jsonb language sql stable set search_path = '' as
$$ select lider.idss_pv_registar(p_tabela, p_godina, p_mjesec); $$;

-- ---------- Pisanje (volatile) ----------
create or replace function public.idss_pv_spremi_nacrt(p_godina int, p_mjesec int, p_sadrzaj jsonb, p_revizija int, p_zahtjev uuid)
returns jsonb language sql volatile set search_path = '' as
$$ select lider.idss_pv_spremi_nacrt(p_godina, p_mjesec, p_sadrzaj, p_revizija, p_zahtjev); $$;

create or replace function public.idss_pv_podnesi(p_godina int, p_mjesec int, p_revizija int, p_zahtjev uuid)
returns jsonb language sql volatile set search_path = '' as
$$ select lider.idss_pv_podnesi(p_godina, p_mjesec, p_revizija, p_zahtjev); $$;

create or replace function public.idss_pv_vrati(p_godina int, p_mjesec int, p_napomena text)
returns jsonb language sql volatile set search_path = '' as
$$ select lider.idss_pv_vrati(p_godina, p_mjesec, p_napomena); $$;

create or replace function public.idss_pv_odobri(p_godina int, p_mjesec int, p_ocjena int)
returns jsonb language sql volatile set search_path = '' as
$$ select lider.idss_pv_odobri(p_godina, p_mjesec, p_ocjena); $$;

create or replace function public.idss_pv_zakljucaj(p_godina int, p_mjesec int)
returns jsonb language sql volatile set search_path = '' as
$$ select lider.idss_pv_zakljucaj(p_godina, p_mjesec); $$;

create or replace function public.idss_pv_registar_upis(p_tabela text, p_podatak jsonb)
returns jsonb language sql volatile set search_path = '' as
$$ select lider.idss_pv_registar_upis(p_tabela, p_podatak); $$;

create or replace function public.idss_pv_registar_brisi(p_tabela text, p_id uuid, p_razlog text)
returns jsonb language sql volatile set search_path = '' as
$$ select lider.idss_pv_registar_brisi(p_tabela, p_id, p_razlog); $$;

-- ---------- Prava pristupa: samo prijavljeni korisnici ----------
revoke execute on function
  public.idss_pv_profil(),
  public.idss_pv_pocetna(int, int),
  public.idss_pv_izvjestaj(int, int),
  public.idss_pv_registar(text, int, int),
  public.idss_pv_spremi_nacrt(int, int, jsonb, int, uuid),
  public.idss_pv_podnesi(int, int, int, uuid),
  public.idss_pv_vrati(int, int, text),
  public.idss_pv_odobri(int, int, int),
  public.idss_pv_zakljucaj(int, int),
  public.idss_pv_registar_upis(text, jsonb),
  public.idss_pv_registar_brisi(text, uuid, text)
from public, anon;

grant execute on function
  public.idss_pv_profil(),
  public.idss_pv_pocetna(int, int),
  public.idss_pv_izvjestaj(int, int),
  public.idss_pv_registar(text, int, int),
  public.idss_pv_spremi_nacrt(int, int, jsonb, int, uuid),
  public.idss_pv_podnesi(int, int, int, uuid),
  public.idss_pv_vrati(int, int, text),
  public.idss_pv_odobri(int, int, int),
  public.idss_pv_zakljucaj(int, int),
  public.idss_pv_registar_upis(text, jsonb),
  public.idss_pv_registar_brisi(text, uuid, text)
to authenticated;

-- =====================================================================
-- IDSS Pedagoško vodstvo — 005 SIGURNOST, PREDAJA I OBRAČUN KPI
-- Faza IV (revizija 05.12.2026.), plan S-1, odluke direktora D1(a) i D2 (ne).
-- Pokreće se kao vlasnik baze POSLIJE 001–004. Idempotentno (može se ponoviti).
-- Ne mijenja podatke: samo definicije funkcija i prava pristupa.
-- Povrat: supabase/005_povrat.sql.
--
-- Sadržaj:
--  1. Ulazne tačke public.idss_pv_* postaju SECURITY DEFINER (search_path ''),
--     šema lider se potpuno zatvara za anon i authenticated (PV-02).
--  2. Sve funkcije šeme lider: search_path = lider, pg_temp (bez public).
--  3. Uloga admin: samo profil i tehničke postavke; nema pristupa izvještajima
--     ni registrima (odluka D2: ne) (PV-03).
--  4. Predaja izvještaja: ispravljena provjera rezultata validacije i obavezna polja
--     usklađena s obrascem (B, E, N) (PV-08).
--  5. Ukupni KPI procenat = prosječna ispunjenost primjenjivih pokazatelja,
--     svaki najviše 100 % (odluka D1a); N/A i MISSING_DATA van obračuna (PV-01).
-- =====================================================================

-- ---------- 2. Pomoćne funkcije: fiksiran search_path ----------
alter function lider.radi_dan(date)                    set search_path = lider, pg_temp;
alter function lider.rok_podnosenja(int, int)          set search_path = lider, pg_temp;
alter function lider.dodaj_radne_dane(date, int)       set search_path = lider, pg_temp;
alter function lider.trenutna_uloga()                  set search_path = lider, pg_temp;
alter function lider.idss_pv_profil()                  set search_path = lider, pg_temp;
alter function lider.idss_pv_vrati(int, int, text)     set search_path = lider, pg_temp;
alter function lider.idss_pv_odobri(int, int, int)    set search_path = lider, pg_temp;
alter function lider.idss_pv_registar_upis(text, jsonb) set search_path = lider, pg_temp;
alter function lider.idss_pv_registar_brisi(text, uuid, text) set search_path = lider, pg_temp;
alter function lider.idss_pv_dodaj_profil(text, text, text, date) set search_path = lider, pg_temp;

-- ---------- 3. Početna: samo lider i direktor ----------
create or replace function lider.idss_pv_pocetna(p_godina int, p_mjesec int)
returns jsonb language plpgsql stable security definer set search_path = lider, pg_temp as $$
declare
  v_rola text := lider.trenutna_uloga();
  v_izv lider.izvjestaji%rowtype;
  v_rez jsonb;
begin
  if v_rola is null or v_rola not in ('lider','direktor') then
    return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Pristup nije dozvoljen.');
  end if;
  if p_godina is null or p_mjesec is null or p_mjesec not between 1 and 12 then
    return jsonb_build_object('ok', false, 'kod', 'PARAMETAR', 'poruka', 'Neispravan period.');
  end if;
  select * into v_izv from lider.izvjestaji where godina = p_godina and mjesec = p_mjesec;

  select jsonb_build_object(
    'izvjestaj', case when v_izv.id is null then null else jsonb_build_object(
      'status', v_izv.status, 'rok_podnosenja', v_izv.rok_podnosenja, 'rok_dopune', v_izv.rok_dopune,
      'na_vrijeme', v_izv.na_vrijeme, 'ciklus', v_izv.ciklus, 'revizija', v_izv.revizija,
      'direktor_napomena', v_izv.direktor_napomena) end,
    'aktivnosti', (select jsonb_build_object(
        'IDSS_plan', count(*) filter (where ustanova = 'IDSS' and planirano),
        'IDSS_real', count(*) filter (where ustanova = 'IDSS' and not planirano),
        'IMH_plan',  count(*) filter (where ustanova = 'IMH' and planirano),
        'IMH_real',  count(*) filter (where ustanova = 'IMH' and not planirano),
        'ZAJEDNICKO_real', count(*) filter (where ustanova = 'ZAJEDNICKO' and not planirano))
      from lider.aktivnosti a where a.godina = p_godina and a.mjesec = p_mjesec),
    'kpi', lider.idss_pv_obracun(p_godina, p_mjesec),
    'preporuke', (select jsonb_build_object(
        'otvorene', count(*) filter (where status in ('OTVORENA','U_TOKU','BLOKIRANA')),
        'ceka_odluku', count(*) filter (where status = 'CEKA_ODLUKU'),
        'istekao_rok', count(*) filter (where rok < current_date and status not in ('PROVJERENA_ZATVORENA','OTKAZANA_UZ_RAZLOG')))
      from lider.preporuke),
    'rizici', (select jsonb_build_object(
        'hitno', count(*) filter (where kategorija = 'HITNO' and status not in ('RJESEN','ZATVOREN_UZ_RAZLOG')),
        'zastita', count(*) filter (where kategorija = 'ZASTITA_DJETETA' and status not in ('RJESEN','ZATVOREN_UZ_RAZLOG')),
        'prioritetno', count(*) filter (where kategorija = 'PRIORITETNO' and status not in ('RJESEN','ZATVOREN_UZ_RAZLOG')))
      from lider.rizici),
    'rok_podnosenja', lider.rok_podnosenja(p_godina, p_mjesec),
    'pregledi', (select coalesce(jsonb_agg(jsonb_build_object('vrsta', vrsta, 'datum', datum) order by vrsta), '[]'::jsonb) from lider.pregledi),
    'datum_pocetka', (select datum_pocetka from lider.profili where id = auth.uid())
  ) into v_rez;

  return jsonb_build_object('ok', true, 'kod', 'U_REDU', 'poruka', '', 'podaci', v_rez);
end $$;

-- ---------- 3. Izvještaj: samo lider i direktor ----------
create or replace function lider.idss_pv_izvjestaj(p_godina int, p_mjesec int)
returns jsonb language plpgsql stable security definer set search_path = lider, pg_temp as $$
declare
  v_rola text := lider.trenutna_uloga();
  v_izv lider.izvjestaji%rowtype;
begin
  if v_rola is null or v_rola not in ('lider','direktor') then
    return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Pristup nije dozvoljen.');
  end if;
  if p_godina is null or p_mjesec is null or p_mjesec not between 1 and 12 then
    return jsonb_build_object('ok', false, 'kod', 'PARAMETAR', 'poruka', 'Neispravan period.');
  end if;
  select * into v_izv from lider.izvjestaji where godina = p_godina and mjesec = p_mjesec;
  return jsonb_build_object('ok', true, 'kod', 'U_REDU', 'poruka', '',
    'izvjestaj', case when v_izv.id is null then null else to_jsonb(v_izv) end,
    'snimci', case when v_izv.id is null then '[]'::jsonb else
      coalesce((select jsonb_agg(jsonb_build_object('ciklus', ciklus, 'snimljeno_u', snimljeno_u)
                    order by ciklus) from lider.izvjestaj_snimci where izvjestaj_id = v_izv.id), '[]'::jsonb) end,
    'aktivnosti', coalesce((select jsonb_agg(to_jsonb(a) order by a.kreiran) from lider.aktivnosti a
                    where a.godina = p_godina and a.mjesec = p_mjesec), '[]'::jsonb),
    'kpi', coalesce((select jsonb_agg(to_jsonb(k) order by k.kod, k.ustanova) from lider.kpi_rezultati k
                    where k.godina = p_godina and k.mjesec = p_mjesec), '[]'::jsonb));
end $$;

-- ---------- 3. Nacrt: samo lider ----------
create or replace function lider.idss_pv_spremi_nacrt(p_godina int, p_mjesec int, p_sadrzaj jsonb, p_revizija int, p_zahtjev uuid)
returns jsonb language plpgsql security definer set search_path = lider, pg_temp as $$
declare
  v_rola text := lider.trenutna_uloga();
  v_izv lider.izvjestaji%rowtype;
begin
  if v_rola is null then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Pristup nije dozvoljen.'); end if;
  if v_rola <> 'lider' then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Samo lider uređuje nacrt.'); end if;
  if p_godina is null or p_mjesec is null or p_mjesec not between 1 and 12 then
    return jsonb_build_object('ok', false, 'kod', 'PARAMETAR', 'poruka', 'Neispravan period.'); end if;
  if p_sadrzaj is null or jsonb_typeof(p_sadrzaj) <> 'object' then
    return jsonb_build_object('ok', false, 'kod', 'PARAMETAR', 'poruka', 'Sadržaj nije ispravan.'); end if;

  select * into v_izv from lider.izvjestaji where godina = p_godina and mjesec = p_mjesec for update;
  if v_izv.id is null then
    insert into lider.izvjestaji (autor_id, godina, mjesec, status, sadrzaj, revizija, posljednji_zahtjev, rok_podnosenja)
    values (auth.uid(), p_godina, p_mjesec, 'nacrt', p_sadrzaj, 1, p_zahtjev, lider.rok_podnosenja(p_godina, p_mjesec))
    returning * into v_izv;
  else
    if v_izv.status not in ('nacrt','vracen') then
      return jsonb_build_object('ok', false, 'kod', 'ZAKLJUCANO', 'poruka', 'Izvještaj je predat i ne može se tiho mijenjati.');
    end if;
    if p_revizija is distinct from v_izv.revizija then
      return jsonb_build_object('ok', false, 'kod', 'ZASTARJELO', 'poruka', 'Nacrt je istovremeno izmijenjen. Osvježite stranicu i spojite izmjene.');
    end if;
    if p_zahtjev is not null and p_zahtjev = v_izv.posljednji_zahtjev then
      return jsonb_build_object('ok', true, 'kod', 'VEC_SAUVANO', 'poruka', 'Zahtjev je već obrađen.', 'revizija', v_izv.revizija);
    end if;
    update lider.izvjestaji set sadrzaj = p_sadrzaj, revizija = revizija + 1, posljednji_zahtjev = p_zahtjev,
           azuriran = now(), rok_dopune = case when v_izv.status = 'vracen' then v_izv.rok_dopune else null end
    where id = v_izv.id returning * into v_izv;
  end if;

  insert into lider.revizorski_trag (aktor_id, akcija, entitet, entitet_id, sazetak)
  values (auth.uid(), 'SPREMI_NACRT', 'izvjestaj', v_izv.id::text,
          jsonb_build_object('godina', p_godina, 'mjesec', p_mjesec, 'revizija', v_izv.revizija));
  return jsonb_build_object('ok', true, 'kod', 'U_REDU', 'poruka', 'Nacrt je sačuvan.', 'revizija', v_izv.revizija);
end $$;

-- ---------- 4. Validacija predaje: obavezna polja obrasca ----------
-- B: postignuća i prioriteti; E: najmanje jedan popunjen analitički red; N: opća procjena i fokus.
-- Ista pravila provjerava i preglednik (logika.js, nedostajuObavezna).
create or replace function lider.idss_pv_validiraj(p_sadrzaj jsonb)
returns jsonb language plpgsql stable security definer set search_path = lider, pg_temp as $$
declare
  v_polja text[] := '{}';
begin
  if btrim(coalesce(p_sadrzaj #>> '{B,postignuca}', '')) = '' then v_polja := array_append(v_polja, 'B_postignuca'); end if;
  if btrim(coalesce(p_sadrzaj #>> '{B,prioriteti}', '')) = '' then v_polja := array_append(v_polja, 'B_prioriteti'); end if;
  if coalesce(jsonb_typeof(p_sadrzaj -> 'E'), '') <> 'array'
     or not exists (select 1 from jsonb_array_elements(p_sadrzaj -> 'E') r
                    where jsonb_typeof(r) = 'object'
                      and exists (select 1 from jsonb_each_text(r) e where btrim(coalesce(e.value, '')) <> '')) then
    v_polja := array_append(v_polja, 'E_harmonizacija'); end if;
  if btrim(coalesce(p_sadrzaj #>> '{N,opca_procjena}', '')) = '' then v_polja := array_append(v_polja, 'N_opca_procjena'); end if;
  if btrim(coalesce(p_sadrzaj #>> '{N,fokus_narednog}', '')) = '' then v_polja := array_append(v_polja, 'N_fokus_narednog'); end if;
  return jsonb_build_object('ok', cardinality(v_polja) = 0, 'polja', to_jsonb(v_polja));
end $$;

-- ---------- 3./4. Podnošenje: samo lider; ispravna provjera validacije ----------
create or replace function lider.idss_pv_podnesi(p_godina int, p_mjesec int, p_revizija int, p_zahtjev uuid)
returns jsonb language plpgsql security definer set search_path = lider, pg_temp as $$
declare
  v_rola text := lider.trenutna_uloga();
  v_izv lider.izvjestaji%rowtype;
  v_valid jsonb;
begin
  if v_rola is null then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Pristup nije dozvoljen.'); end if;
  if v_rola <> 'lider' then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Samo lider podnosi izvještaj.'); end if;

  select * into v_izv from lider.izvjestaji where godina = p_godina and mjesec = p_mjesec for update;
  if v_izv.id is null then return jsonb_build_object('ok', false, 'kod', 'NE_POSTOJI', 'poruka', 'Nacrt ne postoji.'); end if;
  if p_zahtjev is not null and p_zahtjev = v_izv.posljednji_zahtjev and v_izv.status = 'podnesen' then
    return jsonb_build_object('ok', true, 'kod', 'VEC_PODNESENO', 'poruka', 'Izvještaj je već podnesen.', 'ciklus', v_izv.ciklus); end if;
  if v_izv.status not in ('nacrt','vracen') then
    return jsonb_build_object('ok', false, 'kod', 'STATUS', 'poruka', 'Izvještaj nije u stanju za podnošenje.'); end if;
  if p_revizija is distinct from v_izv.revizija then
    return jsonb_build_object('ok', false, 'kod', 'ZASTARJELO', 'poruka', 'Sadržaj je promijenjen. Sačuvajte nacrt pa pokušajte ponovo.'); end if;

  v_valid := lider.idss_pv_validiraj(v_izv.sadrzaj);
  if not coalesce((v_valid ->> 'ok')::boolean, false) then
    return jsonb_build_object('ok', false, 'kod', 'VALIDACIJA', 'poruka', 'Obavezna polja nisu popunjena.', 'polja', v_valid -> 'polja');
  end if;

  insert into lider.izvjestaj_snimci (izvjestaj_id, ciklus, sadrzaj, snimio_id)
  values (v_izv.id, v_izv.ciklus + 1, v_izv.sadrzaj, auth.uid());

  update lider.izvjestaji set status = 'podnesen', ciklus = ciklus + 1, podnesen_u = now(),
         posljednji_zahtjev = p_zahtjev, na_vrijeme = (current_date <= rok_podnosenja),
         rok_dopune = case when status = 'vracen' then null else rok_dopune end
  where id = v_izv.id returning * into v_izv;

  insert into lider.revizorski_trag (aktor_id, akcija, entitet, entitet_id, sazetak)
  values (auth.uid(), 'PODNESENO', 'izvjestaj', v_izv.id::text,
          jsonb_build_object('godina', p_godina, 'mjesec', p_mjesec, 'ciklus', v_izv.ciklus, 'na_vrijeme', v_izv.na_vrijeme));
  return jsonb_build_object('ok', true, 'kod', 'U_REDU', 'poruka', 'Izvještaj je podnesen.', 'ciklus', v_izv.ciklus, 'na_vrijeme', v_izv.na_vrijeme);
end $$;

-- ---------- 3. Zaključavanje: samo direktor ----------
create or replace function lider.idss_pv_zakljucaj(p_godina int, p_mjesec int)
returns jsonb language plpgsql security definer set search_path = lider, pg_temp as $$
declare
  v_rola text := lider.trenutna_uloga();
  v_izv lider.izvjestaji%rowtype;
begin
  if v_rola is null then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Pristup nije dozvoljen.'); end if;
  if v_rola <> 'direktor' then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Samo direktor zaključava period.'); end if;

  select * into v_izv from lider.izvjestaji where godina = p_godina and mjesec = p_mjesec for update;
  if v_izv.id is null or v_izv.status <> 'odobren' then
    return jsonb_build_object('ok', false, 'kod', 'STATUS', 'poruka', 'Samo odobren izvještaj se može zaključati.'); end if;

  update lider.izvjestaji set status = 'zakljucan', zakljucan_u = now() where id = v_izv.id returning * into v_izv;
  insert into lider.revizorski_trag (aktor_id, akcija, entitet, entitet_id, sazetak)
  values (auth.uid(), 'ZAKLJUCANO', 'izvjestaj', v_izv.id::text,
          jsonb_build_object('godina', p_godina, 'mjesec', p_mjesec));
  return jsonb_build_object('ok', true, 'kod', 'U_REDU', 'poruka', 'Period je zaključan.');
end $$;

-- ---------- 3. Registar (čitanje): samo lider i direktor (D2: admin ne čita registre) ----------
create or replace function lider.idss_pv_registar(p_tabela text, p_godina int, p_mjesec int)
returns jsonb language plpgsql stable security definer set search_path = lider, pg_temp as $$
declare
  v_rola text := lider.trenutna_uloga();
  v_god int := coalesce(p_godina, 2024);
  v_mj int := coalesce(p_mjesec, 1);
begin
  if v_rola is null or v_rola not in ('lider','direktor') then
    return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Pristup nije dozvoljen.');
  end if;
  case p_tabela
    when 'aktivnosti' then
      return jsonb_build_object('ok', true, 'podaci',
        coalesce((select jsonb_agg(to_jsonb(a) order by a.kreiran) from lider.aktivnosti a
                  where (p_godina is null or (a.godina = v_god and a.mjesec = v_mj))), '[]'::jsonb));
    when 'kpi_rezultati' then
      return jsonb_build_object('ok', true, 'podaci',
        coalesce((select jsonb_agg(to_jsonb(k) order by k.kod, k.ustanova) from lider.kpi_rezultati k
                  where (p_godina is null or (k.godina = v_god and k.mjesec = v_mj))), '[]'::jsonb));
    when 'mentorske_sesije' then
      return jsonb_build_object('ok', true, 'podaci',
        coalesce((select jsonb_agg(to_jsonb(s) order by s.datum desc) from lider.mentorske_sesije s), '[]'::jsonb));
    when 'radionice' then
      return jsonb_build_object('ok', true, 'podaci',
        coalesce((select jsonb_agg(to_jsonb(r) order by r.datum desc) from lider.radionice r), '[]'::jsonb));
    when 'potencijali' then
      return jsonb_build_object('ok', true, 'podaci',
        coalesce((select jsonb_agg(to_jsonb(p) order by p.kreiran desc) from lider.potencijali p), '[]'::jsonb));
    when 'tranzicije_koraci' then
      return jsonb_build_object('ok', true, 'podaci',
        coalesce((select jsonb_agg(to_jsonb(t) order by t.tranzicija, t.godina, t.kreiran) from lider.tranzicije_koraci t), '[]'::jsonb));
    when 'preporuke' then
      return jsonb_build_object('ok', true, 'podaci',
        coalesce((select jsonb_agg(to_jsonb(p) order by p.kreiran desc) from lider.preporuke p), '[]'::jsonb));
    when 'rizici' then
      return jsonb_build_object('ok', true, 'podaci',
        coalesce((select jsonb_agg(to_jsonb(r) order by r.datum_uocen desc) from lider.rizici r), '[]'::jsonb));
    when 'pregledi' then
      return jsonb_build_object('ok', true, 'podaci',
        coalesce((select jsonb_agg(to_jsonb(p) order by p.vrsta) from lider.pregledi p), '[]'::jsonb));
    else
      return jsonb_build_object('ok', false, 'kod', 'TABELA', 'poruka', 'Nepoznata tabela.');
  end case;
end $$;

-- ---------- 5. Obračun KPI (odluka D1a) ----------
-- Ispunjenost pokazatelja (svaki najviše 100 %):
--   * jedinica da/ne:          stvarno ≥ 1 → 100, inače 0
--   * cilj „≥ N …“ (mjesečni broj ili procenat): stvarno / N × 100
-- N/A, MISSING_DATA i prazna vrijednost: van obračuna (ne računaju se kao nula).
-- Ukupno = zaokružen prosjek ispunjenosti primjenjivih pokazatelja.
-- Safety & Compliance Override: kritican_propust označava direktan neuspjeh nezavisno od procenta.
create or replace function lider.idss_pv_obracun(p_godina int, p_mjesec int)
returns jsonb language plpgsql stable security definer set search_path = lider, pg_temp as $$
declare
  v_rola text := lider.trenutna_uloga();
  v_prag_zeleno int := 80;
  v_prag_zuto int := 50;
  v_stavke jsonb;
  v_ukupno numeric;
begin
  if v_rola is null or v_rola not in ('lider','direktor') then
    return null;
  end if;
  select coalesce((vrijednost #>> '{}')::int, 80) into v_prag_zeleno from lider.postavke where kljuc = 'prag_zeleno';
  select coalesce((vrijednost #>> '{}')::int, 50) into v_prag_zuto from lider.postavke where kljuc = 'prag_zuto';

  with x as (
    select k.kod, k.ustanova, k.stvarno, k.znak, k.kritican_propust, d.cilj,
      nullif(replace(substring(d.cilj from '^≥\s*([0-9]+(?:[.,][0-9]+)?)'), ',', '.'), '')::numeric as cilj_broj,
      d.jedinica
    from lider.kpi_definicije d
    join lider.kpi_rezultati k on k.kod = d.kod and k.ustanova = d.ustanova
    where d.aktivan and k.godina = p_godina and k.mjesec = p_mjesec
  ), y as (
    select x.*,
      case
        when x.znak <> 'OK' or x.stvarno is null then null
        when x.jedinica = 'da/ne' then case when x.stvarno >= 1 then 100.0 else 0.0 end
        when x.cilj_broj > 0 then round(least(100.0, x.stvarno / x.cilj_broj * 100), 2)
        else null
      end as procent
    from x
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'kod', kod, 'ustanova', ustanova, 'cilj', cilj, 'stvarno', stvarno, 'znak', znak,
           'procent', procent, 'kritican_propust', kritican_propust) order by kod, ustanova), '[]'::jsonb),
         round(avg(procent))
    into v_stavke, v_ukupno
    from y;

  return jsonb_build_object(
    'stavke', v_stavke,
    'ukupno', v_ukupno,
    'kritican_propust', exists (select 1 from lider.kpi_rezultati
                                where godina = p_godina and mjesec = p_mjesec and kritican_propust),
    'prag_zeleno', v_prag_zeleno, 'prag_zuto', v_prag_zuto);
end $$;

-- ---------- 1. Javne ulazne tačke: SECURITY DEFINER, prazan search_path ----------
-- Identitet pozivaoca ostaje auth.uid() (JWT); unutrašnje funkcije same provjeravaju ulogu.
create or replace function public.idss_pv_profil()
returns jsonb language sql stable security definer set search_path = '' as
$$ select lider.idss_pv_profil(); $$;

create or replace function public.idss_pv_pocetna(p_godina int, p_mjesec int)
returns jsonb language sql stable security definer set search_path = '' as
$$ select lider.idss_pv_pocetna(p_godina, p_mjesec); $$;

create or replace function public.idss_pv_izvjestaj(p_godina int, p_mjesec int)
returns jsonb language sql stable security definer set search_path = '' as
$$ select lider.idss_pv_izvjestaj(p_godina, p_mjesec); $$;

create or replace function public.idss_pv_registar(p_tabela text, p_godina int, p_mjesec int)
returns jsonb language sql stable security definer set search_path = '' as
$$ select lider.idss_pv_registar(p_tabela, p_godina, p_mjesec); $$;

create or replace function public.idss_pv_spremi_nacrt(p_godina int, p_mjesec int, p_sadrzaj jsonb, p_revizija int, p_zahtjev uuid)
returns jsonb language sql volatile security definer set search_path = '' as
$$ select lider.idss_pv_spremi_nacrt(p_godina, p_mjesec, p_sadrzaj, p_revizija, p_zahtjev); $$;

create or replace function public.idss_pv_podnesi(p_godina int, p_mjesec int, p_revizija int, p_zahtjev uuid)
returns jsonb language sql volatile security definer set search_path = '' as
$$ select lider.idss_pv_podnesi(p_godina, p_mjesec, p_revizija, p_zahtjev); $$;

create or replace function public.idss_pv_vrati(p_godina int, p_mjesec int, p_napomena text)
returns jsonb language sql volatile security definer set search_path = '' as
$$ select lider.idss_pv_vrati(p_godina, p_mjesec, p_napomena); $$;

create or replace function public.idss_pv_odobri(p_godina int, p_mjesec int, p_ocjena int)
returns jsonb language sql volatile security definer set search_path = '' as
$$ select lider.idss_pv_odobri(p_godina, p_mjesec, p_ocjena); $$;

create or replace function public.idss_pv_zakljucaj(p_godina int, p_mjesec int)
returns jsonb language sql volatile security definer set search_path = '' as
$$ select lider.idss_pv_zakljucaj(p_godina, p_mjesec); $$;

create or replace function public.idss_pv_registar_upis(p_tabela text, p_podatak jsonb)
returns jsonb language sql volatile security definer set search_path = '' as
$$ select lider.idss_pv_registar_upis(p_tabela, p_podatak); $$;

create or replace function public.idss_pv_registar_brisi(p_tabela text, p_id uuid, p_razlog text)
returns jsonb language sql volatile security definer set search_path = '' as
$$ select lider.idss_pv_registar_brisi(p_tabela, p_id, p_razlog); $$;

-- ---------- 1. Prava pristupa ----------
-- Šema lider: bez ikakvog pristupa za klijentske uloge (ni tabele ni funkcije).
revoke all on schema lider from public, anon, authenticated;
revoke all on all tables in schema lider from public, anon, authenticated;
revoke all on all sequences in schema lider from public, anon, authenticated;
revoke all on all functions in schema lider from public, anon, authenticated;
alter default privileges in schema lider revoke all on functions from public, anon, authenticated;
alter default privileges in schema lider revoke all on tables from public, anon, authenticated;
alter default privileges in schema lider revoke all on sequences from public, anon, authenticated;

-- Javne ulazne tačke: samo prijavljeni korisnici (funkcija sama odbija račun bez profila).
revoke all on function
  public.idss_pv_profil(),
  public.idss_pv_pocetna(int, int),
  public.idss_pv_izvjestaj(int, int),
  public.idss_pv_registar(text, int, int),
  public.idss_pv_spremi_nacrt(int, int, jsonb, int, uuid),
  public.idss_pv_podnesi(int, int, int, uuid),
  public.idss_pv_vrati(int, int, text),
  public.idss_pv_odobri(int, int, int),
  public.idss_pv_zakljucaj(int, int),
  public.idss_pv_registar_upis(text, jsonb),
  public.idss_pv_registar_brisi(text, uuid, text)
from public, anon;

grant execute on function
  public.idss_pv_profil(),
  public.idss_pv_pocetna(int, int),
  public.idss_pv_izvjestaj(int, int),
  public.idss_pv_registar(text, int, int),
  public.idss_pv_spremi_nacrt(int, int, jsonb, int, uuid),
  public.idss_pv_podnesi(int, int, int, uuid),
  public.idss_pv_vrati(int, int, text),
  public.idss_pv_odobri(int, int, int),
  public.idss_pv_zakljucaj(int, int),
  public.idss_pv_registar_upis(text, jsonb),
  public.idss_pv_registar_brisi(text, uuid, text)
to authenticated;

-- =====================================================================
-- IDSS Pedagoško vodstvo — 006 DIREKTOR: SVA PRAVA
-- Odluka direktora 05.12.2026.: „admin je direktor@idss.ba i on ima apsolutno sva prava
-- i sve uvide“. Uloga direktor (pored pregleda, vraćanja, odobravanja i zaključavanja) sada:
--   * uređuje nacrt i podnosi mjesečni izvještaj (kao lider);
--   * upisuje u sve registre i briše bilo koji zapis (lider briše samo svoje);
--   * vidi ekran Administracija (klijent).
-- Sve radnje ostaju zabilježene u revizorskom tragu s identitetom onoga ko ih je izvršio.
-- Uloga lider i (nekorištena) uloga admin se ne mijenjaju. Ne mijenja podatke ni prava pristupa.
-- Pokreće se POSLIJE 001–005. Idempotentno. Povrat: supabase/006_povrat.sql.
-- =====================================================================

CREATE OR REPLACE FUNCTION lider.idss_pv_spremi_nacrt(p_godina integer, p_mjesec integer, p_sadrzaj jsonb, p_revizija integer, p_zahtjev uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'lider', 'pg_temp'
AS $function$
declare
  v_rola text := lider.trenutna_uloga();
  v_izv lider.izvjestaji%rowtype;
begin
  if v_rola is null then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Pristup nije dozvoljen.'); end if;
  if v_rola not in ('lider','direktor') then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Samo lider i direktor uređuju nacrt.'); end if;
  if p_godina is null or p_mjesec is null or p_mjesec not between 1 and 12 then
    return jsonb_build_object('ok', false, 'kod', 'PARAMETAR', 'poruka', 'Neispravan period.'); end if;
  if p_sadrzaj is null or jsonb_typeof(p_sadrzaj) <> 'object' then
    return jsonb_build_object('ok', false, 'kod', 'PARAMETAR', 'poruka', 'Sadržaj nije ispravan.'); end if;

  select * into v_izv from lider.izvjestaji where godina = p_godina and mjesec = p_mjesec for update;
  if v_izv.id is null then
    insert into lider.izvjestaji (autor_id, godina, mjesec, status, sadrzaj, revizija, posljednji_zahtjev, rok_podnosenja)
    values (auth.uid(), p_godina, p_mjesec, 'nacrt', p_sadrzaj, 1, p_zahtjev, lider.rok_podnosenja(p_godina, p_mjesec))
    returning * into v_izv;
  else
    if v_izv.status not in ('nacrt','vracen') then
      return jsonb_build_object('ok', false, 'kod', 'ZAKLJUCANO', 'poruka', 'Izvještaj je predat i ne može se tiho mijenjati.');
    end if;
    if p_revizija is distinct from v_izv.revizija then
      return jsonb_build_object('ok', false, 'kod', 'ZASTARJELO', 'poruka', 'Nacrt je istovremeno izmijenjen. Osvježite stranicu i spojite izmjene.');
    end if;
    if p_zahtjev is not null and p_zahtjev = v_izv.posljednji_zahtjev then
      return jsonb_build_object('ok', true, 'kod', 'VEC_SAUVANO', 'poruka', 'Zahtjev je već obrađen.', 'revizija', v_izv.revizija);
    end if;
    update lider.izvjestaji set sadrzaj = p_sadrzaj, revizija = revizija + 1, posljednji_zahtjev = p_zahtjev,
           azuriran = now(), rok_dopune = case when v_izv.status = 'vracen' then v_izv.rok_dopune else null end
    where id = v_izv.id returning * into v_izv;
  end if;

  insert into lider.revizorski_trag (aktor_id, akcija, entitet, entitet_id, sazetak)
  values (auth.uid(), 'SPREMI_NACRT', 'izvjestaj', v_izv.id::text,
          jsonb_build_object('godina', p_godina, 'mjesec', p_mjesec, 'revizija', v_izv.revizija));
  return jsonb_build_object('ok', true, 'kod', 'U_REDU', 'poruka', 'Nacrt je sačuvan.', 'revizija', v_izv.revizija);
end $function$
;

CREATE OR REPLACE FUNCTION lider.idss_pv_podnesi(p_godina integer, p_mjesec integer, p_revizija integer, p_zahtjev uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'lider', 'pg_temp'
AS $function$
declare
  v_rola text := lider.trenutna_uloga();
  v_izv lider.izvjestaji%rowtype;
  v_valid jsonb;
begin
  if v_rola is null then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Pristup nije dozvoljen.'); end if;
  if v_rola not in ('lider','direktor') then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Samo lider i direktor podnose izvještaj.'); end if;

  select * into v_izv from lider.izvjestaji where godina = p_godina and mjesec = p_mjesec for update;
  if v_izv.id is null then return jsonb_build_object('ok', false, 'kod', 'NE_POSTOJI', 'poruka', 'Nacrt ne postoji.'); end if;
  if p_zahtjev is not null and p_zahtjev = v_izv.posljednji_zahtjev and v_izv.status = 'podnesen' then
    return jsonb_build_object('ok', true, 'kod', 'VEC_PODNESENO', 'poruka', 'Izvještaj je već podnesen.', 'ciklus', v_izv.ciklus); end if;
  if v_izv.status not in ('nacrt','vracen') then
    return jsonb_build_object('ok', false, 'kod', 'STATUS', 'poruka', 'Izvještaj nije u stanju za podnošenje.'); end if;
  if p_revizija is distinct from v_izv.revizija then
    return jsonb_build_object('ok', false, 'kod', 'ZASTARJELO', 'poruka', 'Sadržaj je promijenjen. Sačuvajte nacrt pa pokušajte ponovo.'); end if;

  v_valid := lider.idss_pv_validiraj(v_izv.sadrzaj);
  if not coalesce((v_valid ->> 'ok')::boolean, false) then
    return jsonb_build_object('ok', false, 'kod', 'VALIDACIJA', 'poruka', 'Obavezna polja nisu popunjena.', 'polja', v_valid -> 'polja');
  end if;

  insert into lider.izvjestaj_snimci (izvjestaj_id, ciklus, sadrzaj, snimio_id)
  values (v_izv.id, v_izv.ciklus + 1, v_izv.sadrzaj, auth.uid());

  update lider.izvjestaji set status = 'podnesen', ciklus = ciklus + 1, podnesen_u = now(),
         posljednji_zahtjev = p_zahtjev, na_vrijeme = (current_date <= rok_podnosenja),
         rok_dopune = case when status = 'vracen' then null else rok_dopune end
  where id = v_izv.id returning * into v_izv;

  insert into lider.revizorski_trag (aktor_id, akcija, entitet, entitet_id, sazetak)
  values (auth.uid(), 'PODNESENO', 'izvjestaj', v_izv.id::text,
          jsonb_build_object('godina', p_godina, 'mjesec', p_mjesec, 'ciklus', v_izv.ciklus, 'na_vrijeme', v_izv.na_vrijeme));
  return jsonb_build_object('ok', true, 'kod', 'U_REDU', 'poruka', 'Izvještaj je podnesen.', 'ciklus', v_izv.ciklus, 'na_vrijeme', v_izv.na_vrijeme);
end $function$
;

CREATE OR REPLACE FUNCTION lider.idss_pv_registar_upis(p_tabela text, p_podatak jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'lider', 'pg_temp'
AS $function$
declare
  v_rola text := lider.trenutna_uloga();
  v_id uuid := nullif(p_podatak #>> '{id}', '');
  v_godina int := nullif(p_podatak #>> '{godina}', '')::int;
  v_mjesec int := nullif(p_podatak #>> '{mjesec}', '')::int;
  v_tekst text;
begin
  if v_rola is null then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Pristup nije dozvoljen.'); end if;
  if v_rola not in ('lider','direktor','admin') then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Samo lider i direktor unose podatke.'); end if;
  if p_podatak is null or jsonb_typeof(p_podatak) <> 'object' then
    return jsonb_build_object('ok', false, 'kod', 'PARAMETAR', 'poruka', 'Podatak nije ispravan.'); end if;

  case p_tabela
    when 'aktivnosti' then
      if v_rola = 'admin' then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Admin ne unosi operativne podatke.'); end if;
      if v_godina is null or v_mjesec not between 1 and 12 then
        return jsonb_build_object('ok', false, 'kod', 'PARAMETAR', 'poruka', 'Godina i mjesec su obavezni.'); end if;
      v_tekst := coalesce(p_podatak #>> '{naslov}', '');
      if char_length(btrim(v_tekst)) < 3 then
        return jsonb_build_object('ok', false, 'kod', 'VALIDACIJA', 'poruka', 'Naslov je obavezan (najmanje 3 znaka).'); end if;
      if v_id is null then
        insert into lider.aktivnosti (autor_id, godina, mjesec, ustanova, vrsta, planirano, naslov, opis, datum, dokaz, kpi_kod)
        values (auth.uid(), v_godina, v_mjesec,
                coalesce(p_podatak #>> '{ustanova}', 'ZAJEDNICKO'),
                coalesce(p_podatak #>> '{vrsta}', 'DRUGO'),
                coalesce((p_podatak #>> '{planirano}')::boolean, false),
                btrim(v_tekst), nullif(p_podatak #>> '{opis}', ''), nullif(p_podatak #>> '{datum}', '')::date,
                nullif(p_podatak #>> '{dokaz}', ''), nullif(p_podatak #>> '{kpi_kod}', ''))
        returning aktivnosti.id into v_id;
      else
        update lider.aktivnosti set ustanova = coalesce(p_podatak #>> '{ustanova}', ustanova),
               vrsta = coalesce(p_podatak #>> '{vrsta}', vrsta),
               planirano = coalesce((p_podatak #>> '{planirano}')::boolean, planirano),
               naslov = btrim(v_tekst), opis = nullif(p_podatak #>> '{opis}', ''),
               datum = nullif(p_podatak #>> '{datum}', '')::date,
               dokaz = nullif(p_podatak #>> '{dokaz}', ''),
               kpi_kod = nullif(p_podatak #>> '{kpi_kod}', ''), azuriran = now()
        where id = v_id returning aktivnosti.id into v_id;
        if v_id is null then return jsonb_build_object('ok', false, 'kod', 'NE_POSTOJI', 'poruka', 'Zapis ne postoji.'); end if;
      end if;
    when 'kpi_rezultati' then
      if v_rola = 'admin' then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Admin ne unosi operativne podatke.'); end if;
      if v_godina is null or v_mjesec not between 1 and 12 or coalesce(p_podatak #>> '{kod}', '') = '' then
        return jsonb_build_object('ok', false, 'kod', 'PARAMETAR', 'poruka', 'KPI kod, godina i mjesec su obavezni.'); end if;
      insert into lider.kpi_rezultati (kod, ustanova, godina, mjesec, stvarno, znak, dokaz, razlog, korektivna_mjera, odgovorna, rok, kritican_propust, autor_id)
      values (p_podatak #>> '{kod}',
              coalesce(p_podatak #>> '{ustanova}', 'ZAJEDNICKO'), v_godina, v_mjesec,
              nullif(p_podatak #>> '{stvarno}', '')::numeric,
              coalesce(p_podatak #>> '{znak}', 'OK'),
              nullif(p_podatak #>> '{dokaz}', ''), nullif(p_podatak #>> '{razlog}', ''),
              nullif(p_podatak #>> '{korektivna_mjera}', ''), nullif(p_podatak #>> '{odgovorna}', ''),
              nullif(p_podatak #>> '{rok}', '')::date,
              coalesce((p_podatak #>> '{kritican_propust}')::boolean, false), auth.uid())
      on conflict (kod, ustanova, godina, mjesec) do update set
        stvarno = excluded.stvarno, znak = excluded.znak, dokaz = excluded.dokaz, razlog = excluded.razlog,
        korektivna_mjera = excluded.korektivna_mjera, odgovorna = excluded.odgovorna, rok = excluded.rok,
        kritican_propust = excluded.kritican_propust, azuriran = now()
      returning kpi_rezultati.id into v_id;
    when 'mentorske_sesije' then
      if v_rola = 'admin' then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Admin ne unosi operativne podatke.'); end if;
      if nullif(p_podatak #>> '{datum}', '')::date is null or coalesce(p_podatak #>> '{tema}', '') = ''
         or nullif(p_podatak #>> '{trajanje_min}', '')::int is null then
        return jsonb_build_object('ok', false, 'kod', 'VALIDACIJA', 'poruka', 'Datum, trajanje i tema su obavezni.'); end if;
      if v_id is null then
        insert into lider.mentorske_sesije (autor_id, osoba, ustanova, datum, trajanje_min, tema, cilj, dogovoreni_koraci, rok_koraka, naredni_termin, opazanja)
        values (auth.uid(), coalesce(p_podatak #>> '{osoba}', 'ADNANA_AGIC'),
                coalesce(p_podatak #>> '{ustanova}', 'IDSS'),
                (p_podatak #>> '{datum}')::date,
                (p_podatak #>> '{trajanje_min}')::int,
                btrim(p_podatak #>> '{tema}'), nullif(p_podatak #>> '{cilj}', ''),
                nullif(p_podatak #>> '{dogovoreni_koraci}', ''), nullif(p_podatak #>> '{rok_koraka}', '')::date,
                nullif(p_podatak #>> '{naredni_termin}', '')::date, nullif(p_podatak #>> '{opazanja}', ''))
        returning mentorske_sesije.id into v_id;
      else
        update lider.mentorske_sesije set osoba = coalesce(p_podatak #>> '{osoba}', osoba),
               ustanova = coalesce(p_podatak #>> '{ustanova}', ustanova),
               datum = (p_podatak #>> '{datum}')::date,
               trajanje_min = (p_podatak #>> '{trajanje_min}')::int,
               tema = btrim(p_podatak #>> '{tema}'), cilj = nullif(p_podatak #>> '{cilj}', ''),
               dogovoreni_koraci = nullif(p_podatak #>> '{dogovoreni_koraci}', ''),
               rok_koraka = nullif(p_podatak #>> '{rok_koraka}', '')::date,
               naredni_termin = nullif(p_podatak #>> '{naredni_termin}', '')::date,
               opazanja = nullif(p_podatak #>> '{opazanja}', ''), azuriran = now()
        where id = v_id returning mentorske_sesije.id into v_id;
        if v_id is null then return jsonb_build_object('ok', false, 'kod', 'NE_POSTOJI', 'poruka', 'Zapis ne postoji.'); end if;
      end if;
    when 'radionice' then
      if v_rola = 'admin' then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Admin ne unosi operativne podatke.'); end if;
      if nullif(p_podatak #>> '{datum}', '')::date is null or coalesce(p_podatak #>> '{tema}', '') = '' then
        return jsonb_build_object('ok', false, 'kod', 'VALIDACIJA', 'poruka', 'Datum i tema su obavezni.'); end if;
      if v_id is null then
        insert into lider.radionice (autor_id, ustanova, ciljna_grupa, tema, cilj, datum, evaluacija, primjena)
        values (auth.uid(), coalesce(p_podatak #>> '{ustanova}', 'ZAJEDNICKO'),
                coalesce(p_podatak #>> '{ciljna_grupa}', 'STRUCNO_OSOBLJE'),
                btrim(p_podatak #>> '{tema}'), nullif(p_podatak #>> '{cilj}', ''),
                (p_podatak #>> '{datum}')::date,
                nullif(p_podatak #>> '{evaluacija}', ''), nullif(p_podatak #>> '{primjena}', ''))
        returning radionice.id into v_id;
      else
        update lider.radionice set ustanova = coalesce(p_podatak #>> '{ustanova}', ustanova),
               ciljna_grupa = coalesce(p_podatak #>> '{ciljna_grupa}', ciljna_grupa),
               tema = btrim(p_podatak #>> '{tema}'), cilj = nullif(p_podatak #>> '{cilj}', ''),
               datum = (p_podatak #>> '{datum}')::date,
               evaluacija = nullif(p_podatak #>> '{evaluacija}', ''),
               primjena = nullif(p_podatak #>> '{primjena}', ''), azuriran = now()
        where id = v_id returning radionice.id into v_id;
        if v_id is null then return jsonb_build_object('ok', false, 'kod', 'NE_POSTOJI', 'poruka', 'Zapis ne postoji.'); end if;
      end if;
    when 'potencijali' then
      if v_rola = 'admin' then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Admin ne unosi operativne podatke.'); end if;
      if coalesce(p_podatak #>> '{oznaka}', '') = '' or coalesce(p_podatak #>> '{domen}', '') = ''
         or coalesce(p_podatak #>> '{cilj}', '') = '' then
        return jsonb_build_object('ok', false, 'kod', 'VALIDACIJA', 'poruka', 'Anonimizirana oznaka, domen i cilj su obavezni.'); end if;
      if v_id is null then
        insert into lider.potencijali (autor_id, ustanova, oznaka, domen, izvori, glas_djeteta, cilj, plan_obogacivanja, odgovorna, pocetak, pregled, status, dobrobit)
        values (auth.uid(), coalesce(p_podatak #>> '{ustanova}', 'IDSS'),
                btrim(p_podatak #>> '{oznaka}'), btrim(p_podatak #>> '{domen}'),
                nullif(p_podatak #>> '{izvori}', ''), nullif(p_podatak #>> '{glas_djeteta}', ''),
                btrim(p_podatak #>> '{cilj}'), nullif(p_podatak #>> '{plan_obogacivanja}', ''),
                nullif(p_podatak #>> '{odgovorna}', ''), nullif(p_podatak #>> '{pocetak}', '')::date,
                nullif(p_podatak #>> '{pregled}', '')::date,
                coalesce(p_podatak #>> '{status}', 'UOCAVANJE'), nullif(p_podatak #>> '{dobrobit}', ''))
        returning potencijali.id into v_id;
      else
        update lider.potencijali set ustanova = coalesce(p_podatak #>> '{ustanova}', ustanova),
               oznaka = btrim(p_podatak #>> '{oznaka}'), domen = btrim(p_podatak #>> '{domen}'),
               izvori = nullif(p_podatak #>> '{izvori}', ''), glas_djeteta = nullif(p_podatak #>> '{glas_djeteta}', ''),
               cilj = btrim(p_podatak #>> '{cilj}'), plan_obogacivanja = nullif(p_podatak #>> '{plan_obogacivanja}', ''),
               odgovorna = nullif(p_podatak #>> '{odgovorna}', ''),
               pocetak = nullif(p_podatak #>> '{pocetak}', '')::date,
               pregled = nullif(p_podatak #>> '{pregled}', '')::date,
               status = coalesce(p_podatak #>> '{status}', status),
               dobrobit = nullif(p_podatak #>> '{dobrobit}', ''), azuriran = now()
        where id = v_id returning potencijali.id into v_id;
        if v_id is null then return jsonb_build_object('ok', false, 'kod', 'NE_POSTOJI', 'poruka', 'Zapis ne postoji.'); end if;
      end if;
    when 'tranzicije_koraci' then
      if v_rola = 'admin' then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Admin ne unosi operativne podatke.'); end if;
      if coalesce(p_podatak #>> '{tranzicija}', '') = '' or coalesce(p_podatak #>> '{naziv}', '') = ''
         or v_godina is null then
        return jsonb_build_object('ok', false, 'kod', 'VALIDACIJA', 'poruka', 'Tranzicija, naziv i godina su obavezni.'); end if;
      if v_id is null then
        insert into lider.tranzicije_koraci (autor_id, tranzicija, godina, naziv, datum_plan, datum_real, status, dokaz, napomena)
        values (auth.uid(), p_podatak #>> '{tranzicija}', v_godina, btrim(p_podatak #>> '{naziv}'),
                nullif(p_podatak #>> '{datum_plan}', '')::date, nullif(p_podatak #>> '{datum_real}', '')::date,
                coalesce(p_podatak #>> '{status}', 'PLANIRANO'), nullif(p_podatak #>> '{dokaz}', ''),
                nullif(p_podatak #>> '{napomena}', ''))
        returning tranzicije_koraci.id into v_id;
      else
        update lider.tranzicije_koraci set tranzicija = coalesce(p_podatak #>> '{tranzicija}', tranzicija),
               godina = v_godina, naziv = btrim(p_podatak #>> '{naziv}'),
               datum_plan = nullif(p_podatak #>> '{datum_plan}', '')::date,
               datum_real = nullif(p_podatak #>> '{datum_real}', '')::date,
               status = coalesce(p_podatak #>> '{status}', status),
               dokaz = nullif(p_podatak #>> '{dokaz}', ''), napomena = nullif(p_podatak #>> '{napomena}', ''), azuriran = now()
        where id = v_id returning tranzicije_koraci.id into v_id;
        if v_id is null then return jsonb_build_object('ok', false, 'kod', 'NE_POSTOJI', 'poruka', 'Zapis ne postoji.'); end if;
      end if;
    when 'preporuke' then
      if v_rola = 'admin' then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Admin ne unosi operativne podatke.'); end if;
      if coalesce(p_podatak #>> '{oblast}', '') = '' or coalesce(p_podatak #>> '{izvor_fakat}', '') = ''
         or coalesce(p_podatak #>> '{opis_potrebe}', '') = '' or coalesce(p_podatak #>> '{mjera}', '') = ''
         or coalesce(p_podatak #>> '{odgovorna}', '') = '' then
        return jsonb_build_object('ok', false, 'kod', 'VALIDACIJA', 'poruka', 'Oblast, činjenica, potreba, mjera i odgovorna osoba su obavezni.'); end if;
      if v_id is null then
        insert into lider.preporuke (autor_id, ustanova, oblast, izvor_fakat, opis_potrebe, prioritet, mjera, odgovorna, rok, status, dokaz, razlog_statusa, datum_zatvaranja)
        values (auth.uid(), coalesce(p_podatak #>> '{ustanova}', 'ZAJEDNICKO'),
                btrim(p_podatak #>> '{oblast}'), btrim(p_podatak #>> '{izvor_fakat}'),
                btrim(p_podatak #>> '{opis_potrebe}'), coalesce(p_podatak #>> '{prioritet}', 'SREDNJI'),
                btrim(p_podatak #>> '{mjera}'), btrim(p_podatak #>> '{odgovorna}'),
                nullif(p_podatak #>> '{rok}', '')::date, coalesce(p_podatak #>> '{status}', 'OTVORENA'),
                nullif(p_podatak #>> '{dokaz}', ''), nullif(p_podatak #>> '{razlog_statusa}', ''),
                nullif(p_podatak #>> '{datum_zatvaranja}', '')::date)
        returning preporuke.id into v_id;
      else
        update lider.preporuke set ustanova = coalesce(p_podatak #>> '{ustanova}', ustanova),
               oblast = btrim(p_podatak #>> '{oblast}'), izvor_fakat = btrim(p_podatak #>> '{izvor_fakat}'),
               opis_potrebe = btrim(p_podatak #>> '{opis_potrebe}'),
               prioritet = coalesce(p_podatak #>> '{prioritet}', prioritet),
               mjera = btrim(p_podatak #>> '{mjera}'), odgovorna = btrim(p_podatak #>> '{odgovorna}'),
               rok = nullif(p_podatak #>> '{rok}', '')::date,
               status = coalesce(p_podatak #>> '{status}', status),
               dokaz = nullif(p_podatak #>> '{dokaz}', ''),
               razlog_statusa = nullif(p_podatak #>> '{razlog_statusa}', ''),
               datum_zatvaranja = nullif(p_podatak #>> '{datum_zatvaranja}', '')::date, azuriran = now()
        where id = v_id returning preporuke.id into v_id;
        if v_id is null then return jsonb_build_object('ok', false, 'kod', 'NE_POSTOJI', 'poruka', 'Zapis ne postoji.'); end if;
      end if;
    when 'rizici' then
      if v_rola = 'admin' then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Admin ne unosi operativne podatke.'); end if;
      if coalesce(p_podatak #>> '{opis}', '') = '' then
        return jsonb_build_object('ok', false, 'kod', 'VALIDACIJA', 'poruka', 'Opis rizika je obavezan.'); end if;
      if v_id is null then
        insert into lider.rizici (autor_id, ustanova, kategorija, opis, datum_uocen, status, odgovorna, sljedeci_korak, rok, protokol_ref)
        values (auth.uid(), coalesce(p_podatak #>> '{ustanova}', 'ZAJEDNICKO'),
                coalesce(p_podatak #>> '{kategorija}', 'PRIORITETNO'), btrim(p_podatak #>> '{opis}'),
                coalesce(nullif(p_podatak #>> '{datum_uocen}', '')::date, current_date),
                coalesce(p_podatak #>> '{status}', 'OTVOREN'), nullif(p_podatak #>> '{odgovorna}', ''),
                nullif(p_podatak #>> '{sljedeci_korak}', ''), nullif(p_podatak #>> '{rok}', '')::date,
                nullif(p_podatak #>> '{protokol_ref}', ''))
        returning rizici.id into v_id;
      else
        update lider.rizici set ustanova = coalesce(p_podatak #>> '{ustanova}', ustanova),
               kategorija = coalesce(p_podatak #>> '{kategorija}', kategorija),
               opis = btrim(p_podatak #>> '{opis}'),
               datum_uocen = coalesce(nullif(p_podatak #>> '{datum_uocen}', '')::date, datum_uocen),
               status = coalesce(p_podatak #>> '{status}', status),
               odgovorna = nullif(p_podatak #>> '{odgovorna}', ''),
               sljedeci_korak = nullif(p_podatak #>> '{sljedeci_korak}', ''),
               rok = nullif(p_podatak #>> '{rok}', '')::date,
               protokol_ref = nullif(p_podatak #>> '{protokol_ref}', ''), azuriran = now()
        where id = v_id returning rizici.id into v_id;
        if v_id is null then return jsonb_build_object('ok', false, 'kod', 'NE_POSTOJI', 'poruka', 'Zapis ne postoji.'); end if;
      end if;
    when 'pregledi' then
      if v_rola = 'admin' then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Admin ne unosi operativne podatke.'); end if;
      if nullif(p_podatak #>> '{datum}', '')::date is null or coalesce(p_podatak #>> '{vrsta}', '') = '' then
        return jsonb_build_object('ok', false, 'kod', 'VALIDACIJA', 'poruka', 'Vrsta i datum pregleda su obavezni.'); end if;
      insert into lider.pregledi (autor_id, vrsta, datum, obuhvat, procjena, rezultati, problemi, korekcije, odluke, sljedeci_ciljevi)
      values (auth.uid(), p_podatak #>> '{vrsta}', (p_podatak #>> '{datum}')::date,
              nullif(p_podatak #>> '{obuhvat}', ''), nullif(p_podatak #>> '{procjena}', ''),
              nullif(p_podatak #>> '{rezultati}', ''), nullif(p_podatak #>> '{problemi}', ''),
              nullif(p_podatak #>> '{korekcije}', ''), nullif(p_podatak #>> '{odluke}', ''),
              nullif(p_podatak #>> '{sljedeci_ciljevi}', ''))
      on conflict (vrsta) do update set datum = excluded.datum, obuhvat = excluded.obuhvat,
        procjena = excluded.procjena, rezultati = excluded.rezultati, problemi = excluded.problemi,
        korekcije = excluded.korekcije, odluke = excluded.odluke, sljedeci_ciljevi = excluded.sljedeci_ciljevi
      returning pregledi.id into v_id;
    else
      return jsonb_build_object('ok', false, 'kod', 'TABELA', 'poruka', 'Nepoznata tabela.');
  end case;

  insert into lider.revizorski_trag (aktor_id, akcija, entitet, entitet_id, sazetak)
  values (auth.uid(), 'UPIS', p_tabela, v_id::text,
          jsonb_build_object('id', v_id, 'godina', v_godina, 'mjesec', v_mjesec));
  return jsonb_build_object('ok', true, 'kod', 'U_REDU', 'poruka', 'Zapis je sačuvan.', 'id', v_id);
end $function$
;

CREATE OR REPLACE FUNCTION lider.idss_pv_registar_brisi(p_tabela text, p_id uuid, p_razlog text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'lider', 'pg_temp'
AS $function$
declare
  v_rola text := lider.trenutna_uloga();
begin
  if v_rola is null then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Pristup nije dozvoljen.'); end if;
  if v_rola not in ('lider','direktor') then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Samo lider i direktor brišu zapise.'); end if;
  if p_razlog is null or char_length(btrim(p_razlog)) < 3 then
    return jsonb_build_object('ok', false, 'kod', 'PARAMETAR', 'poruka', 'Razlog brisanja je obavezan.'); end if;
  case p_tabela
    when 'aktivnosti' then delete from lider.aktivnosti where id = p_id and (autor_id = auth.uid() or v_rola = 'direktor');
    when 'mentorske_sesije' then delete from lider.mentorske_sesije where id = p_id and (autor_id = auth.uid() or v_rola = 'direktor');
    when 'radionice' then delete from lider.radionice where id = p_id and (autor_id = auth.uid() or v_rola = 'direktor');
    when 'potencijali' then delete from lider.potencijali where id = p_id and (autor_id = auth.uid() or v_rola = 'direktor');
    when 'tranzicije_koraci' then delete from lider.tranzicije_koraci where id = p_id and (autor_id = auth.uid() or v_rola = 'direktor');
    when 'kpi_rezultati' then delete from lider.kpi_rezultati where id = p_id;
    else return jsonb_build_object('ok', false, 'kod', 'TABELA', 'poruka', 'Brisanje nije dozvoljeno za ovu tabelu.');
  end case;
  if not found then
    return jsonb_build_object('ok', false, 'kod', 'NE_POSTOJI', 'poruka', 'Zapis ne postoji ili nije vaš.');
  end if;
  insert into lider.revizorski_trag (aktor_id, akcija, entitet, entitet_id, sazetak)
  values (auth.uid(), 'BRISANJE', p_tabela, p_id::text, jsonb_build_object('razlog', btrim(p_razlog)));
  return jsonb_build_object('ok', true, 'kod', 'U_REDU', 'poruka', 'Zapis je obrisan (evidentirano u revizorskom tragu).');
end $function$
;

-- =====================================================================
-- IDSS Pedagoško vodstvo — 007 ZAŠTITA PODATAKA I PROVJERA UNOSA (paket A, 05.12.2026.)
-- Nalazi stres-testa (IZVJESTAJ_STRES_TEST_SVE_TRI_APLIKACIJE_2026-12-05.md):
--   S-1  revizorski trag i snimci podnesenih izvještaja nepromjenjivi su i u samoj bazi
--        (kao Pedagog i Psiholog); odobren/zaključan izvještaj ne može se prepraviti ni
--        direktnim SQL-om; podnesen izvještaj se ne briše.
--   N-1  ograničenje veličine nacrta (256 KB, dubina 10) i zapisa registra (64 KB).
--   N-2  upis u registre provjerava tipove i vraća poruku uz polje umjesto sirove greške.
-- Ne mijenja postojeće podatke ni prava pristupa. Pokreće se POSLIJE 001–006. Idempotentno.
-- Povrat: supabase/007_povrat.sql.
-- =====================================================================

-- ---------- S-1: nepromjenjivost ----------
create or replace function lider.zabrani_izmjenu() returns trigger
language plpgsql set search_path = lider, pg_temp as $$
begin
  raise exception 'Zapis je nepromjenjiv (%.%).', tg_table_schema, tg_table_name using errcode = '42501';
end $$;

create or replace function lider.zastita_izvjestaja() returns trigger
language plpgsql set search_path = lider, pg_temp as $$
begin
  if tg_op = 'DELETE' then
    if old.status <> 'nacrt' or old.ciklus > 0 then
      raise exception 'Podneseni izvještaj se ne briše.' using errcode = '42501';
    end if;
    return old;
  end if;
  if old.status = 'zakljucan' then
    raise exception 'Zaključan izvještaj se ne mijenja.' using errcode = '42501';
  end if;
  if old.status = 'odobren' and (new.status <> 'zakljucan' or new.sadrzaj is distinct from old.sadrzaj
      or new.direktor_ocjena is distinct from old.direktor_ocjena or new.ciklus <> old.ciklus) then
    raise exception 'Odobren izvještaj se samo zaključava.' using errcode = '42501';
  end if;
  if old.status = 'podnesen' and new.sadrzaj is distinct from old.sadrzaj then
    raise exception 'Sadržaj podnesenog izvještaja se ne mijenja.' using errcode = '42501';
  end if;
  return new;
end $$;

revoke all on function lider.zabrani_izmjenu() from public;
revoke all on function lider.zastita_izvjestaja() from public;

drop trigger if exists snimci_nepromjenjivi on lider.izvjestaj_snimci;
create trigger snimci_nepromjenjivi before update or delete on lider.izvjestaj_snimci
  for each row execute function lider.zabrani_izmjenu();
drop trigger if exists snimci_bez_truncate on lider.izvjestaj_snimci;
create trigger snimci_bez_truncate before truncate on lider.izvjestaj_snimci
  for each statement execute function lider.zabrani_izmjenu();

drop trigger if exists trag_nepromjenjiv on lider.revizorski_trag;
create trigger trag_nepromjenjiv before update or delete on lider.revizorski_trag
  for each row execute function lider.zabrani_izmjenu();
drop trigger if exists trag_bez_truncate on lider.revizorski_trag;
create trigger trag_bez_truncate before truncate on lider.revizorski_trag
  for each statement execute function lider.zabrani_izmjenu();

drop trigger if exists izvjestaj_zastita on lider.izvjestaji;
create trigger izvjestaj_zastita before update or delete on lider.izvjestaji
  for each row execute function lider.zastita_izvjestaja();
drop trigger if exists izvjestaj_bez_truncate on lider.izvjestaji;
create trigger izvjestaj_bez_truncate before truncate on lider.izvjestaji
  for each statement execute function lider.zabrani_izmjenu();

-- ---------- N-1: dubina JSON-a (zaustavlja se na granica+1) ----------
create or replace function lider.json_dubina(j jsonb, granica int) returns int
language sql immutable set search_path = lider, pg_temp as $$
  with recursive t(v, d) as (
    select j, 1
    union all
    select e.value, t.d + 1 from t,
      lateral (select value from jsonb_each(case when jsonb_typeof(t.v) = 'object' then t.v end)
               union all
               select value from jsonb_array_elements(case when jsonb_typeof(t.v) = 'array' then t.v end)) e
    where t.d <= granica)
  select max(d) from t $$;
revoke all on function lider.json_dubina(jsonb, int) from public;

CREATE OR REPLACE FUNCTION lider.idss_pv_spremi_nacrt(p_godina integer, p_mjesec integer, p_sadrzaj jsonb, p_revizija integer, p_zahtjev uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'lider', 'pg_temp'
AS $function$
declare
  v_rola text := lider.trenutna_uloga();
  v_izv lider.izvjestaji%rowtype;
begin
  if v_rola is null then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Pristup nije dozvoljen.'); end if;
  if v_rola not in ('lider','direktor') then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Samo lider i direktor uređuju nacrt.'); end if;
  if p_godina is null or p_mjesec is null or p_mjesec not between 1 and 12 then
    return jsonb_build_object('ok', false, 'kod', 'PARAMETAR', 'poruka', 'Neispravan period.'); end if;
  if p_sadrzaj is null or jsonb_typeof(p_sadrzaj) <> 'object' then
    return jsonb_build_object('ok', false, 'kod', 'PARAMETAR', 'poruka', 'Sadržaj nije ispravan.'); end if;
  -- 007 (N-1): ograničenje veličine i dubine (kao Psiholog: 256 KB)
  if pg_column_size(p_sadrzaj) > 262144 then
    return jsonb_build_object('ok', false, 'kod', 'PREVELIK_UNOS', 'poruka', 'Izvještaj je prevelik. Skratite tekstove i pokušajte ponovo.'); end if;
  if lider.json_dubina(p_sadrzaj, 10) > 10 then
    return jsonb_build_object('ok', false, 'kod', 'PARAMETAR', 'poruka', 'Sadržaj nije ispravan (previše ugniježđen).'); end if;

  select * into v_izv from lider.izvjestaji where godina = p_godina and mjesec = p_mjesec for update;
  if v_izv.id is null then
    insert into lider.izvjestaji (autor_id, godina, mjesec, status, sadrzaj, revizija, posljednji_zahtjev, rok_podnosenja)
    values (auth.uid(), p_godina, p_mjesec, 'nacrt', p_sadrzaj, 1, p_zahtjev, lider.rok_podnosenja(p_godina, p_mjesec))
    returning * into v_izv;
  else
    if v_izv.status not in ('nacrt','vracen') then
      return jsonb_build_object('ok', false, 'kod', 'ZAKLJUCANO', 'poruka', 'Izvještaj je predat i ne može se tiho mijenjati.');
    end if;
    if p_revizija is distinct from v_izv.revizija then
      return jsonb_build_object('ok', false, 'kod', 'ZASTARJELO', 'poruka', 'Nacrt je istovremeno izmijenjen. Osvježite stranicu i spojite izmjene.');
    end if;
    if p_zahtjev is not null and p_zahtjev = v_izv.posljednji_zahtjev then
      return jsonb_build_object('ok', true, 'kod', 'VEC_SAUVANO', 'poruka', 'Zahtjev je već obrađen.', 'revizija', v_izv.revizija);
    end if;
    update lider.izvjestaji set sadrzaj = p_sadrzaj, revizija = revizija + 1, posljednji_zahtjev = p_zahtjev,
           azuriran = now(), rok_dopune = case when v_izv.status = 'vracen' then v_izv.rok_dopune else null end
    where id = v_izv.id returning * into v_izv;
  end if;

  insert into lider.revizorski_trag (aktor_id, akcija, entitet, entitet_id, sazetak)
  values (auth.uid(), 'SPREMI_NACRT', 'izvjestaj', v_izv.id::text,
          jsonb_build_object('godina', p_godina, 'mjesec', p_mjesec, 'revizija', v_izv.revizija));
  return jsonb_build_object('ok', true, 'kod', 'U_REDU', 'poruka', 'Nacrt je sačuvan.', 'revizija', v_izv.revizija);
end $function$
;

CREATE OR REPLACE FUNCTION lider.idss_pv_registar_upis(p_tabela text, p_podatak jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'lider', 'pg_temp'
AS $function$
declare
  v_rola text := lider.trenutna_uloga();
  v_id uuid;
  v_godina int;
  v_mjesec int;
  v_tekst text;
  v_polje text;
  v_tip text;
  v_ogr text;
  v_kol text;
begin
  if v_rola is null then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Pristup nije dozvoljen.'); end if;
  if v_rola not in ('lider','direktor','admin') then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Samo lider i direktor unose podatke.'); end if;
  if p_podatak is null or jsonb_typeof(p_podatak) <> 'object' then
    return jsonb_build_object('ok', false, 'kod', 'PARAMETAR', 'poruka', 'Podatak nije ispravan.'); end if;
  -- 007 (N-1): ograničenje veličine jednog zapisa
  if pg_column_size(p_podatak) > 65536 then
    return jsonb_build_object('ok', false, 'kod', 'PREVELIK_UNOS', 'poruka', 'Zapis je prevelik. Skratite tekstove i pokušajte ponovo.'); end if;
  -- 007 (N-2): provjera tipova prije upisa, s porukom uz polje (umjesto „Greška na serveru“)
  for v_polje, v_tip in select k, t from (values
      ('datum','date'),('rok','date'),('rok_koraka','date'),('naredni_termin','date'),('pocetak','date'),('pregled','date'),
      ('datum_plan','date'),('datum_real','date'),('datum_uocen','date'),('datum_zatvaranja','date'),
      ('godina','integer'),('mjesec','integer'),('trajanje_min','integer'),('stvarno','numeric'),
      ('planirano','boolean'),('kritican_propust','boolean'),('id','uuid')) v(k, t)
  loop
    -- svaki tip ima zaseban poziv: pg_input_is_valid pamti tip s prvog poziva na istom mjestu u kodu
    if nullif(p_podatak ->> v_polje, '') is not null and not (case v_tip
         when 'date'    then pg_input_is_valid(p_podatak ->> v_polje, 'date')
         when 'integer' then pg_input_is_valid(p_podatak ->> v_polje, 'integer')
         when 'numeric' then pg_input_is_valid(p_podatak ->> v_polje, 'numeric')
         when 'boolean' then pg_input_is_valid(p_podatak ->> v_polje, 'boolean')
         else                pg_input_is_valid(p_podatak ->> v_polje, 'uuid') end) then
      return jsonb_build_object('ok', false, 'kod', 'VALIDACIJA', 'polje', v_polje, 'poruka', format('Polje „%s“ nije ispravno: %s.', v_polje,
        case v_tip when 'date' then 'očekuje se postojeći datum (GGGG-MM-DD)' when 'integer' then 'očekuje se cijeli broj'
                   when 'numeric' then 'očekuje se broj' when 'boolean' then 'očekuje se da ili ne' else 'neispravna oznaka zapisa' end));
    end if;
  end loop;
  v_id := nullif(p_podatak #>> '{id}', '');
  v_godina := nullif(p_podatak #>> '{godina}', '')::int;
  v_mjesec := nullif(p_podatak #>> '{mjesec}', '')::int;

  begin

  case p_tabela
    when 'aktivnosti' then
      if v_rola = 'admin' then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Admin ne unosi operativne podatke.'); end if;
      if v_godina is null or v_mjesec not between 1 and 12 then
        return jsonb_build_object('ok', false, 'kod', 'PARAMETAR', 'poruka', 'Godina i mjesec su obavezni.'); end if;
      v_tekst := coalesce(p_podatak #>> '{naslov}', '');
      if char_length(btrim(v_tekst)) < 3 then
        return jsonb_build_object('ok', false, 'kod', 'VALIDACIJA', 'poruka', 'Naslov je obavezan (najmanje 3 znaka).'); end if;
      if v_id is null then
        insert into lider.aktivnosti (autor_id, godina, mjesec, ustanova, vrsta, planirano, naslov, opis, datum, dokaz, kpi_kod)
        values (auth.uid(), v_godina, v_mjesec,
                coalesce(p_podatak #>> '{ustanova}', 'ZAJEDNICKO'),
                coalesce(p_podatak #>> '{vrsta}', 'DRUGO'),
                coalesce((p_podatak #>> '{planirano}')::boolean, false),
                btrim(v_tekst), nullif(p_podatak #>> '{opis}', ''), nullif(p_podatak #>> '{datum}', '')::date,
                nullif(p_podatak #>> '{dokaz}', ''), nullif(p_podatak #>> '{kpi_kod}', ''))
        returning aktivnosti.id into v_id;
      else
        update lider.aktivnosti set ustanova = coalesce(p_podatak #>> '{ustanova}', ustanova),
               vrsta = coalesce(p_podatak #>> '{vrsta}', vrsta),
               planirano = coalesce((p_podatak #>> '{planirano}')::boolean, planirano),
               naslov = btrim(v_tekst), opis = nullif(p_podatak #>> '{opis}', ''),
               datum = nullif(p_podatak #>> '{datum}', '')::date,
               dokaz = nullif(p_podatak #>> '{dokaz}', ''),
               kpi_kod = nullif(p_podatak #>> '{kpi_kod}', ''), azuriran = now()
        where id = v_id returning aktivnosti.id into v_id;
        if v_id is null then return jsonb_build_object('ok', false, 'kod', 'NE_POSTOJI', 'poruka', 'Zapis ne postoji.'); end if;
      end if;
    when 'kpi_rezultati' then
      if v_rola = 'admin' then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Admin ne unosi operativne podatke.'); end if;
      if v_godina is null or v_mjesec not between 1 and 12 or coalesce(p_podatak #>> '{kod}', '') = '' then
        return jsonb_build_object('ok', false, 'kod', 'PARAMETAR', 'poruka', 'KPI kod, godina i mjesec su obavezni.'); end if;
      insert into lider.kpi_rezultati (kod, ustanova, godina, mjesec, stvarno, znak, dokaz, razlog, korektivna_mjera, odgovorna, rok, kritican_propust, autor_id)
      values (p_podatak #>> '{kod}',
              coalesce(p_podatak #>> '{ustanova}', 'ZAJEDNICKO'), v_godina, v_mjesec,
              nullif(p_podatak #>> '{stvarno}', '')::numeric,
              coalesce(p_podatak #>> '{znak}', 'OK'),
              nullif(p_podatak #>> '{dokaz}', ''), nullif(p_podatak #>> '{razlog}', ''),
              nullif(p_podatak #>> '{korektivna_mjera}', ''), nullif(p_podatak #>> '{odgovorna}', ''),
              nullif(p_podatak #>> '{rok}', '')::date,
              coalesce((p_podatak #>> '{kritican_propust}')::boolean, false), auth.uid())
      on conflict (kod, ustanova, godina, mjesec) do update set
        stvarno = excluded.stvarno, znak = excluded.znak, dokaz = excluded.dokaz, razlog = excluded.razlog,
        korektivna_mjera = excluded.korektivna_mjera, odgovorna = excluded.odgovorna, rok = excluded.rok,
        kritican_propust = excluded.kritican_propust, azuriran = now()
      returning kpi_rezultati.id into v_id;
    when 'mentorske_sesije' then
      if v_rola = 'admin' then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Admin ne unosi operativne podatke.'); end if;
      if nullif(p_podatak #>> '{datum}', '')::date is null or coalesce(p_podatak #>> '{tema}', '') = ''
         or nullif(p_podatak #>> '{trajanje_min}', '')::int is null then
        return jsonb_build_object('ok', false, 'kod', 'VALIDACIJA', 'poruka', 'Datum, trajanje i tema su obavezni.'); end if;
      if v_id is null then
        insert into lider.mentorske_sesije (autor_id, osoba, ustanova, datum, trajanje_min, tema, cilj, dogovoreni_koraci, rok_koraka, naredni_termin, opazanja)
        values (auth.uid(), coalesce(p_podatak #>> '{osoba}', 'ADNANA_AGIC'),
                coalesce(p_podatak #>> '{ustanova}', 'IDSS'),
                (p_podatak #>> '{datum}')::date,
                (p_podatak #>> '{trajanje_min}')::int,
                btrim(p_podatak #>> '{tema}'), nullif(p_podatak #>> '{cilj}', ''),
                nullif(p_podatak #>> '{dogovoreni_koraci}', ''), nullif(p_podatak #>> '{rok_koraka}', '')::date,
                nullif(p_podatak #>> '{naredni_termin}', '')::date, nullif(p_podatak #>> '{opazanja}', ''))
        returning mentorske_sesije.id into v_id;
      else
        update lider.mentorske_sesije set osoba = coalesce(p_podatak #>> '{osoba}', osoba),
               ustanova = coalesce(p_podatak #>> '{ustanova}', ustanova),
               datum = (p_podatak #>> '{datum}')::date,
               trajanje_min = (p_podatak #>> '{trajanje_min}')::int,
               tema = btrim(p_podatak #>> '{tema}'), cilj = nullif(p_podatak #>> '{cilj}', ''),
               dogovoreni_koraci = nullif(p_podatak #>> '{dogovoreni_koraci}', ''),
               rok_koraka = nullif(p_podatak #>> '{rok_koraka}', '')::date,
               naredni_termin = nullif(p_podatak #>> '{naredni_termin}', '')::date,
               opazanja = nullif(p_podatak #>> '{opazanja}', ''), azuriran = now()
        where id = v_id returning mentorske_sesije.id into v_id;
        if v_id is null then return jsonb_build_object('ok', false, 'kod', 'NE_POSTOJI', 'poruka', 'Zapis ne postoji.'); end if;
      end if;
    when 'radionice' then
      if v_rola = 'admin' then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Admin ne unosi operativne podatke.'); end if;
      if nullif(p_podatak #>> '{datum}', '')::date is null or coalesce(p_podatak #>> '{tema}', '') = '' then
        return jsonb_build_object('ok', false, 'kod', 'VALIDACIJA', 'poruka', 'Datum i tema su obavezni.'); end if;
      if v_id is null then
        insert into lider.radionice (autor_id, ustanova, ciljna_grupa, tema, cilj, datum, evaluacija, primjena)
        values (auth.uid(), coalesce(p_podatak #>> '{ustanova}', 'ZAJEDNICKO'),
                coalesce(p_podatak #>> '{ciljna_grupa}', 'STRUCNO_OSOBLJE'),
                btrim(p_podatak #>> '{tema}'), nullif(p_podatak #>> '{cilj}', ''),
                (p_podatak #>> '{datum}')::date,
                nullif(p_podatak #>> '{evaluacija}', ''), nullif(p_podatak #>> '{primjena}', ''))
        returning radionice.id into v_id;
      else
        update lider.radionice set ustanova = coalesce(p_podatak #>> '{ustanova}', ustanova),
               ciljna_grupa = coalesce(p_podatak #>> '{ciljna_grupa}', ciljna_grupa),
               tema = btrim(p_podatak #>> '{tema}'), cilj = nullif(p_podatak #>> '{cilj}', ''),
               datum = (p_podatak #>> '{datum}')::date,
               evaluacija = nullif(p_podatak #>> '{evaluacija}', ''),
               primjena = nullif(p_podatak #>> '{primjena}', ''), azuriran = now()
        where id = v_id returning radionice.id into v_id;
        if v_id is null then return jsonb_build_object('ok', false, 'kod', 'NE_POSTOJI', 'poruka', 'Zapis ne postoji.'); end if;
      end if;
    when 'potencijali' then
      if v_rola = 'admin' then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Admin ne unosi operativne podatke.'); end if;
      if coalesce(p_podatak #>> '{oznaka}', '') = '' or coalesce(p_podatak #>> '{domen}', '') = ''
         or coalesce(p_podatak #>> '{cilj}', '') = '' then
        return jsonb_build_object('ok', false, 'kod', 'VALIDACIJA', 'poruka', 'Anonimizirana oznaka, domen i cilj su obavezni.'); end if;
      if v_id is null then
        insert into lider.potencijali (autor_id, ustanova, oznaka, domen, izvori, glas_djeteta, cilj, plan_obogacivanja, odgovorna, pocetak, pregled, status, dobrobit)
        values (auth.uid(), coalesce(p_podatak #>> '{ustanova}', 'IDSS'),
                btrim(p_podatak #>> '{oznaka}'), btrim(p_podatak #>> '{domen}'),
                nullif(p_podatak #>> '{izvori}', ''), nullif(p_podatak #>> '{glas_djeteta}', ''),
                btrim(p_podatak #>> '{cilj}'), nullif(p_podatak #>> '{plan_obogacivanja}', ''),
                nullif(p_podatak #>> '{odgovorna}', ''), nullif(p_podatak #>> '{pocetak}', '')::date,
                nullif(p_podatak #>> '{pregled}', '')::date,
                coalesce(p_podatak #>> '{status}', 'UOCAVANJE'), nullif(p_podatak #>> '{dobrobit}', ''))
        returning potencijali.id into v_id;
      else
        update lider.potencijali set ustanova = coalesce(p_podatak #>> '{ustanova}', ustanova),
               oznaka = btrim(p_podatak #>> '{oznaka}'), domen = btrim(p_podatak #>> '{domen}'),
               izvori = nullif(p_podatak #>> '{izvori}', ''), glas_djeteta = nullif(p_podatak #>> '{glas_djeteta}', ''),
               cilj = btrim(p_podatak #>> '{cilj}'), plan_obogacivanja = nullif(p_podatak #>> '{plan_obogacivanja}', ''),
               odgovorna = nullif(p_podatak #>> '{odgovorna}', ''),
               pocetak = nullif(p_podatak #>> '{pocetak}', '')::date,
               pregled = nullif(p_podatak #>> '{pregled}', '')::date,
               status = coalesce(p_podatak #>> '{status}', status),
               dobrobit = nullif(p_podatak #>> '{dobrobit}', ''), azuriran = now()
        where id = v_id returning potencijali.id into v_id;
        if v_id is null then return jsonb_build_object('ok', false, 'kod', 'NE_POSTOJI', 'poruka', 'Zapis ne postoji.'); end if;
      end if;
    when 'tranzicije_koraci' then
      if v_rola = 'admin' then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Admin ne unosi operativne podatke.'); end if;
      if coalesce(p_podatak #>> '{tranzicija}', '') = '' or coalesce(p_podatak #>> '{naziv}', '') = ''
         or v_godina is null then
        return jsonb_build_object('ok', false, 'kod', 'VALIDACIJA', 'poruka', 'Tranzicija, naziv i godina su obavezni.'); end if;
      if v_id is null then
        insert into lider.tranzicije_koraci (autor_id, tranzicija, godina, naziv, datum_plan, datum_real, status, dokaz, napomena)
        values (auth.uid(), p_podatak #>> '{tranzicija}', v_godina, btrim(p_podatak #>> '{naziv}'),
                nullif(p_podatak #>> '{datum_plan}', '')::date, nullif(p_podatak #>> '{datum_real}', '')::date,
                coalesce(p_podatak #>> '{status}', 'PLANIRANO'), nullif(p_podatak #>> '{dokaz}', ''),
                nullif(p_podatak #>> '{napomena}', ''))
        returning tranzicije_koraci.id into v_id;
      else
        update lider.tranzicije_koraci set tranzicija = coalesce(p_podatak #>> '{tranzicija}', tranzicija),
               godina = v_godina, naziv = btrim(p_podatak #>> '{naziv}'),
               datum_plan = nullif(p_podatak #>> '{datum_plan}', '')::date,
               datum_real = nullif(p_podatak #>> '{datum_real}', '')::date,
               status = coalesce(p_podatak #>> '{status}', status),
               dokaz = nullif(p_podatak #>> '{dokaz}', ''), napomena = nullif(p_podatak #>> '{napomena}', ''), azuriran = now()
        where id = v_id returning tranzicije_koraci.id into v_id;
        if v_id is null then return jsonb_build_object('ok', false, 'kod', 'NE_POSTOJI', 'poruka', 'Zapis ne postoji.'); end if;
      end if;
    when 'preporuke' then
      if v_rola = 'admin' then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Admin ne unosi operativne podatke.'); end if;
      if coalesce(p_podatak #>> '{oblast}', '') = '' or coalesce(p_podatak #>> '{izvor_fakat}', '') = ''
         or coalesce(p_podatak #>> '{opis_potrebe}', '') = '' or coalesce(p_podatak #>> '{mjera}', '') = ''
         or coalesce(p_podatak #>> '{odgovorna}', '') = '' then
        return jsonb_build_object('ok', false, 'kod', 'VALIDACIJA', 'poruka', 'Oblast, činjenica, potreba, mjera i odgovorna osoba su obavezni.'); end if;
      if v_id is null then
        insert into lider.preporuke (autor_id, ustanova, oblast, izvor_fakat, opis_potrebe, prioritet, mjera, odgovorna, rok, status, dokaz, razlog_statusa, datum_zatvaranja)
        values (auth.uid(), coalesce(p_podatak #>> '{ustanova}', 'ZAJEDNICKO'),
                btrim(p_podatak #>> '{oblast}'), btrim(p_podatak #>> '{izvor_fakat}'),
                btrim(p_podatak #>> '{opis_potrebe}'), coalesce(p_podatak #>> '{prioritet}', 'SREDNJI'),
                btrim(p_podatak #>> '{mjera}'), btrim(p_podatak #>> '{odgovorna}'),
                nullif(p_podatak #>> '{rok}', '')::date, coalesce(p_podatak #>> '{status}', 'OTVORENA'),
                nullif(p_podatak #>> '{dokaz}', ''), nullif(p_podatak #>> '{razlog_statusa}', ''),
                nullif(p_podatak #>> '{datum_zatvaranja}', '')::date)
        returning preporuke.id into v_id;
      else
        update lider.preporuke set ustanova = coalesce(p_podatak #>> '{ustanova}', ustanova),
               oblast = btrim(p_podatak #>> '{oblast}'), izvor_fakat = btrim(p_podatak #>> '{izvor_fakat}'),
               opis_potrebe = btrim(p_podatak #>> '{opis_potrebe}'),
               prioritet = coalesce(p_podatak #>> '{prioritet}', prioritet),
               mjera = btrim(p_podatak #>> '{mjera}'), odgovorna = btrim(p_podatak #>> '{odgovorna}'),
               rok = nullif(p_podatak #>> '{rok}', '')::date,
               status = coalesce(p_podatak #>> '{status}', status),
               dokaz = nullif(p_podatak #>> '{dokaz}', ''),
               razlog_statusa = nullif(p_podatak #>> '{razlog_statusa}', ''),
               datum_zatvaranja = nullif(p_podatak #>> '{datum_zatvaranja}', '')::date, azuriran = now()
        where id = v_id returning preporuke.id into v_id;
        if v_id is null then return jsonb_build_object('ok', false, 'kod', 'NE_POSTOJI', 'poruka', 'Zapis ne postoji.'); end if;
      end if;
    when 'rizici' then
      if v_rola = 'admin' then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Admin ne unosi operativne podatke.'); end if;
      if coalesce(p_podatak #>> '{opis}', '') = '' then
        return jsonb_build_object('ok', false, 'kod', 'VALIDACIJA', 'poruka', 'Opis rizika je obavezan.'); end if;
      if v_id is null then
        insert into lider.rizici (autor_id, ustanova, kategorija, opis, datum_uocen, status, odgovorna, sljedeci_korak, rok, protokol_ref)
        values (auth.uid(), coalesce(p_podatak #>> '{ustanova}', 'ZAJEDNICKO'),
                coalesce(p_podatak #>> '{kategorija}', 'PRIORITETNO'), btrim(p_podatak #>> '{opis}'),
                coalesce(nullif(p_podatak #>> '{datum_uocen}', '')::date, current_date),
                coalesce(p_podatak #>> '{status}', 'OTVOREN'), nullif(p_podatak #>> '{odgovorna}', ''),
                nullif(p_podatak #>> '{sljedeci_korak}', ''), nullif(p_podatak #>> '{rok}', '')::date,
                nullif(p_podatak #>> '{protokol_ref}', ''))
        returning rizici.id into v_id;
      else
        update lider.rizici set ustanova = coalesce(p_podatak #>> '{ustanova}', ustanova),
               kategorija = coalesce(p_podatak #>> '{kategorija}', kategorija),
               opis = btrim(p_podatak #>> '{opis}'),
               datum_uocen = coalesce(nullif(p_podatak #>> '{datum_uocen}', '')::date, datum_uocen),
               status = coalesce(p_podatak #>> '{status}', status),
               odgovorna = nullif(p_podatak #>> '{odgovorna}', ''),
               sljedeci_korak = nullif(p_podatak #>> '{sljedeci_korak}', ''),
               rok = nullif(p_podatak #>> '{rok}', '')::date,
               protokol_ref = nullif(p_podatak #>> '{protokol_ref}', ''), azuriran = now()
        where id = v_id returning rizici.id into v_id;
        if v_id is null then return jsonb_build_object('ok', false, 'kod', 'NE_POSTOJI', 'poruka', 'Zapis ne postoji.'); end if;
      end if;
    when 'pregledi' then
      if v_rola = 'admin' then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Admin ne unosi operativne podatke.'); end if;
      if nullif(p_podatak #>> '{datum}', '')::date is null or coalesce(p_podatak #>> '{vrsta}', '') = '' then
        return jsonb_build_object('ok', false, 'kod', 'VALIDACIJA', 'poruka', 'Vrsta i datum pregleda su obavezni.'); end if;
      insert into lider.pregledi (autor_id, vrsta, datum, obuhvat, procjena, rezultati, problemi, korekcije, odluke, sljedeci_ciljevi)
      values (auth.uid(), p_podatak #>> '{vrsta}', (p_podatak #>> '{datum}')::date,
              nullif(p_podatak #>> '{obuhvat}', ''), nullif(p_podatak #>> '{procjena}', ''),
              nullif(p_podatak #>> '{rezultati}', ''), nullif(p_podatak #>> '{problemi}', ''),
              nullif(p_podatak #>> '{korekcije}', ''), nullif(p_podatak #>> '{odluke}', ''),
              nullif(p_podatak #>> '{sljedeci_ciljevi}', ''))
      on conflict (vrsta) do update set datum = excluded.datum, obuhvat = excluded.obuhvat,
        procjena = excluded.procjena, rezultati = excluded.rezultati, problemi = excluded.problemi,
        korekcije = excluded.korekcije, odluke = excluded.odluke, sljedeci_ciljevi = excluded.sljedeci_ciljevi
      returning pregledi.id into v_id;
    else
      return jsonb_build_object('ok', false, 'kod', 'TABELA', 'poruka', 'Nepoznata tabela.');
  end case;

  insert into lider.revizorski_trag (aktor_id, akcija, entitet, entitet_id, sazetak)
  values (auth.uid(), 'UPIS', p_tabela, v_id::text,
          jsonb_build_object('id', v_id, 'godina', v_godina, 'mjesec', v_mjesec));
  exception when check_violation or foreign_key_violation or not_null_violation or unique_violation
                 or numeric_value_out_of_range or string_data_right_truncation or datetime_field_overflow
                 or invalid_datetime_format or invalid_text_representation then
    get stacked diagnostics v_ogr = constraint_name, v_kol = column_name;
    return jsonb_build_object('ok', false, 'kod', 'VALIDACIJA', 'poruka',
      case
        when v_ogr = 'kpi_rezultati_kod_ustanova_fkey' then 'KPI kod ne postoji za odabranu ustanovu.'
        when v_ogr like '%_fkey' then 'Povezani podatak ne postoji.'
        when v_ogr like '%_check' then format('Vrijednost polja „%s“ nije dozvoljena (provjerite dužinu, raspon ili izbor).',
                                              regexp_replace(regexp_replace(v_ogr, '^' || p_tabela || '_', ''), '_check$', ''))
        when coalesce(v_kol, '') <> '' then format('Polje „%s“ je obavezno.', v_kol)
        when v_ogr is not null and v_ogr <> '' then 'Takav zapis već postoji.'
        else 'Neka vrijednost je izvan dozvoljenog raspona.'
      end);
  end;

  return jsonb_build_object('ok', true, 'kod', 'U_REDU', 'poruka', 'Zapis je sačuvan.', 'id', v_id);
end $function$
;

-- =====================================================================
-- IDSS Pedagoško vodstvo — 008_kalendar.sql (pokreće se POSLIJE 001–007)
-- Školski kalendar 2026/2027 (izvor: IDSS_&_IMH_School_Calendar_2026-2027_FINAL.xlsx), generisano: kalendar/generisi_sql.py — ne uređivati ručno.
-- Ustanove: IDSS osnovna škola, IDSS predškolska grupa, vrtić IMH.
-- * tabela lider.kalendar: svi datumi kalendara (praznici, raspusti, događaji, projekti, važni datumi);
--   čitanje isključivo kroz RPC public.idss_pv_kalendar() za korisnike s profilom u ovoj aplikaciji;
-- * neradni dani (12) upisuju se u lider.neradni_dani; od njih zavise rokovi predaje i dopune.
--   Prema odluci direktora neradni su samo praznici; raspusti i „Staff Training“ nisu.
-- Samo dodaje podatke (on conflict do nothing); postojeće podatke ne mijenja. Idempotentno.
-- Povrat: supabase/008_povrat.sql (neradni dani ostaju — brišu se samo uz odobrenje)
-- =====================================================================

create table if not exists lider.kalendar (
  id             bigint generated always as identity primary key,
  skolska_godina text not null check (skolska_godina ~ '^[0-9]{4}/[0-9]{4}$'),
  ustanova       text not null check (ustanova in ('IDSS', 'IDSS_PREDSKOLSKA', 'IMH')),
  datum_od       date not null,
  datum_do       date not null,
  vrsta          text not null check (vrsta in ('NERADNI', 'RASPUST', 'DOGADJAJ', 'PROJEKT', 'NENASTAVNI', 'VAZAN_DATUM')),
  naziv          text not null check (char_length(btrim(naziv)) between 2 and 160),
  check (datum_do >= datum_od and datum_do - datum_od <= 120),
  unique (ustanova, datum_od, vrsta, naziv)
);
alter table lider.kalendar enable row level security;
revoke all on table lider.kalendar from public, anon, authenticated;

create or replace function lider.idss_pv_kalendar() returns jsonb
language plpgsql stable security definer set search_path = lider, pg_temp as $$
begin
  if lider.trenutna_uloga() is null then
    return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Pristup nije dozvoljen.');
  end if;
  return jsonb_build_object('ok', true, 'danas', (now() at time zone 'Europe/Sarajevo')::date,
                            'stavke', coalesce((select jsonb_agg(jsonb_build_object('ustanova', kal.ustanova, 'od', kal.datum_od, 'do', kal.datum_do,
             'vrsta', kal.vrsta, 'naziv', kal.naziv, 'skolska_godina', kal.skolska_godina)
             order by kal.datum_od, kal.datum_do, kal.ustanova, kal.vrsta, kal.naziv) from lider.kalendar kal), '[]'::jsonb));
end $$;
revoke all on function lider.idss_pv_kalendar() from public, anon, authenticated;

create or replace function public.idss_pv_kalendar()
returns jsonb language sql stable security definer set search_path = '' as
$$ select lider.idss_pv_kalendar(); $$;
revoke all on function public.idss_pv_kalendar() from public, anon;
grant execute on function public.idss_pv_kalendar() to authenticated;

insert into lider.kalendar (skolska_godina, ustanova, datum_od, datum_do, vrsta, naziv) values
  ('2026/2027', 'IDSS', date '2026-09-01', date '2026-09-01', 'VAZAN_DATUM', 'Prvi dan škole'),
  ('2026/2027', 'IDSS', date '2026-09-25', date '2026-09-25', 'DOGADJAJ', 'Roditeljski sastanak'),
  ('2026/2027', 'IDSS', date '2026-10-03', date '2026-10-03', 'DOGADJAJ', 'Dan njemačkog jedinstva'),
  ('2026/2027', 'IDSS', date '2026-10-05', date '2026-10-05', 'VAZAN_DATUM', 'Svjetski dan učitelja'),
  ('2026/2027', 'IDSS', date '2026-10-19', date '2026-10-23', 'RASPUST', 'Jesenji raspust'),
  ('2026/2027', 'IDSS', date '2026-10-31', date '2026-10-31', 'DOGADJAJ', 'Halloween'),
  ('2026/2027', 'IDSS', date '2026-11-11', date '2026-11-11', 'DOGADJAJ', 'Laternenfest (povorka lampiona)'),
  ('2026/2027', 'IDSS', date '2026-11-25', date '2026-11-25', 'NERADNI', 'Dan državnosti BiH'),
  ('2026/2027', 'IDSS', date '2026-11-26', date '2026-11-26', 'DOGADJAJ', 'Dan zahvalnosti'),
  ('2026/2027', 'IDSS', date '2026-12-11', date '2026-12-11', 'DOGADJAJ', 'Zimska priredba'),
  ('2026/2027', 'IDSS', date '2026-12-21', date '2027-01-08', 'RASPUST', 'Zimski raspust'),
  ('2026/2027', 'IDSS', date '2026-12-25', date '2026-12-25', 'NERADNI', 'Božić (katolički)'),
  ('2026/2027', 'IDSS', date '2027-01-01', date '2027-01-01', 'NERADNI', 'Nova godina'),
  ('2026/2027', 'IDSS', date '2027-01-07', date '2027-01-07', 'NERADNI', 'Božić (pravoslavni)'),
  ('2026/2027', 'IDSS', date '2027-01-29', date '2027-01-29', 'VAZAN_DATUM', 'Posljednji dan prvog polugodišta'),
  ('2026/2027', 'IDSS', date '2027-02-01', date '2027-02-01', 'VAZAN_DATUM', 'Prvi dan drugog polugodišta'),
  ('2026/2027', 'IDSS', date '2027-02-08', date '2027-02-08', 'DOGADJAJ', 'Karneval'),
  ('2026/2027', 'IDSS', date '2027-02-19', date '2027-02-19', 'DOGADJAJ', 'Roditeljski sastanak'),
  ('2026/2027', 'IDSS', date '2027-03-01', date '2027-03-01', 'NERADNI', 'Dan nezavisnosti BiH'),
  ('2026/2027', 'IDSS', date '2027-03-08', date '2027-03-08', 'VAZAN_DATUM', 'Dan žena'),
  ('2026/2027', 'IDSS', date '2027-03-09', date '2027-03-09', 'NERADNI', 'Ramazanski bajram'),
  ('2026/2027', 'IDSS', date '2027-03-22', date '2027-03-25', 'PROJEKT', 'Projektna sedmica'),
  ('2026/2027', 'IDSS', date '2027-03-26', date '2027-03-26', 'DOGADJAJ', 'Dan otvorenih vrata'),
  ('2026/2027', 'IDSS', date '2027-03-28', date '2027-03-28', 'NERADNI', 'Uskrs (katolički)'),
  ('2026/2027', 'IDSS', date '2027-03-29', date '2027-04-02', 'RASPUST', 'Proljetni raspust'),
  ('2026/2027', 'IDSS', date '2027-05-01', date '2027-05-01', 'NERADNI', 'Praznik rada'),
  ('2026/2027', 'IDSS', date '2027-05-02', date '2027-05-02', 'NERADNI', 'Praznik rada'),
  ('2026/2027', 'IDSS', date '2027-05-02', date '2027-05-02', 'NERADNI', 'Uskrs (pravoslavni)'),
  ('2026/2027', 'IDSS', date '2027-05-03', date '2027-05-03', 'NERADNI', 'Praznik rada'),
  ('2026/2027', 'IDSS', date '2027-05-09', date '2027-05-09', 'VAZAN_DATUM', 'Majčin dan'),
  ('2026/2027', 'IDSS', date '2027-05-14', date '2027-05-14', 'DOGADJAJ', 'Dan čitanja'),
  ('2026/2027', 'IDSS', date '2027-05-16', date '2027-05-16', 'NERADNI', 'Kurban-bajram'),
  ('2026/2027', 'IDSS', date '2027-05-17', date '2027-05-17', 'NERADNI', 'Kurban-bajram'),
  ('2026/2027', 'IDSS', date '2027-06-04', date '2027-06-04', 'DOGADJAJ', 'Sportski dan'),
  ('2026/2027', 'IDSS', date '2027-06-11', date '2027-06-11', 'DOGADJAJ', 'Ljetni festival (Summerfest)'),
  ('2026/2027', 'IDSS', date '2027-06-21', date '2027-06-21', 'VAZAN_DATUM', 'Posljednji dan škole'),
  ('2026/2027', 'IDSS', date '2027-06-22', date '2027-08-31', 'RASPUST', 'Ljetni raspust'),
  ('2026/2027', 'IDSS', date '2027-08-02', date '2027-08-06', 'PROJEKT', 'Ljetna škola'),
  ('2026/2027', 'IDSS', date '2027-08-09', date '2027-08-13', 'PROJEKT', 'Ljetna škola'),
  ('2026/2027', 'IDSS', date '2027-08-18', date '2027-08-20', 'NENASTAVNI', 'Sedmica pripreme za školsku godinu'),
  ('2026/2027', 'IDSS', date '2027-08-23', date '2027-08-31', 'NENASTAVNI', 'Sedmica pripreme za školsku godinu'),
  ('2026/2027', 'IDSS_PREDSKOLSKA', date '2026-09-25', date '2026-09-25', 'NENASTAVNI', 'Stručno usavršavanje osoblja (bez djece)'),
  ('2026/2027', 'IDSS_PREDSKOLSKA', date '2026-09-28', date '2026-09-28', 'DOGADJAJ', 'Roditeljski sastanak'),
  ('2026/2027', 'IDSS_PREDSKOLSKA', date '2026-10-03', date '2026-10-03', 'DOGADJAJ', 'Dan njemačkog jedinstva'),
  ('2026/2027', 'IDSS_PREDSKOLSKA', date '2026-10-31', date '2026-10-31', 'DOGADJAJ', 'Halloween'),
  ('2026/2027', 'IDSS_PREDSKOLSKA', date '2026-11-11', date '2026-11-11', 'DOGADJAJ', 'Laternenfest (povorka lampiona)'),
  ('2026/2027', 'IDSS_PREDSKOLSKA', date '2026-11-25', date '2026-11-25', 'NERADNI', 'Dan državnosti BiH'),
  ('2026/2027', 'IDSS_PREDSKOLSKA', date '2026-11-26', date '2026-11-26', 'DOGADJAJ', 'Dan zahvalnosti'),
  ('2026/2027', 'IDSS_PREDSKOLSKA', date '2026-12-11', date '2026-12-11', 'DOGADJAJ', 'Zimska priredba'),
  ('2026/2027', 'IDSS_PREDSKOLSKA', date '2026-12-21', date '2027-01-03', 'RASPUST', 'Zimski raspust'),
  ('2026/2027', 'IDSS_PREDSKOLSKA', date '2026-12-25', date '2026-12-25', 'NERADNI', 'Božić (katolički)'),
  ('2026/2027', 'IDSS_PREDSKOLSKA', date '2027-01-01', date '2027-01-01', 'NERADNI', 'Nova godina'),
  ('2026/2027', 'IDSS_PREDSKOLSKA', date '2027-01-07', date '2027-01-07', 'VAZAN_DATUM', 'Božić (pravoslavni)'),
  ('2026/2027', 'IDSS_PREDSKOLSKA', date '2027-02-08', date '2027-02-08', 'DOGADJAJ', 'Karneval'),
  ('2026/2027', 'IDSS_PREDSKOLSKA', date '2027-02-22', date '2027-02-22', 'DOGADJAJ', 'Roditeljski sastanak'),
  ('2026/2027', 'IDSS_PREDSKOLSKA', date '2027-03-01', date '2027-03-01', 'NERADNI', 'Dan nezavisnosti BiH'),
  ('2026/2027', 'IDSS_PREDSKOLSKA', date '2027-03-08', date '2027-03-08', 'VAZAN_DATUM', 'Dan žena'),
  ('2026/2027', 'IDSS_PREDSKOLSKA', date '2027-03-09', date '2027-03-09', 'NERADNI', 'Ramazanski bajram'),
  ('2026/2027', 'IDSS_PREDSKOLSKA', date '2027-03-22', date '2027-03-25', 'PROJEKT', 'Projektna sedmica'),
  ('2026/2027', 'IDSS_PREDSKOLSKA', date '2027-03-26', date '2027-03-26', 'DOGADJAJ', 'Dan otvorenih vrata'),
  ('2026/2027', 'IDSS_PREDSKOLSKA', date '2027-03-28', date '2027-03-28', 'NERADNI', 'Uskrs (katolički)'),
  ('2026/2027', 'IDSS_PREDSKOLSKA', date '2027-03-29', date '2027-04-02', 'RASPUST', 'Proljetni raspust'),
  ('2026/2027', 'IDSS_PREDSKOLSKA', date '2027-04-16', date '2027-04-16', 'NENASTAVNI', 'Stručno usavršavanje osoblja (bez djece)'),
  ('2026/2027', 'IDSS_PREDSKOLSKA', date '2027-05-01', date '2027-05-01', 'NERADNI', 'Praznik rada'),
  ('2026/2027', 'IDSS_PREDSKOLSKA', date '2027-05-02', date '2027-05-02', 'NERADNI', 'Praznik rada'),
  ('2026/2027', 'IDSS_PREDSKOLSKA', date '2027-05-02', date '2027-05-02', 'NERADNI', 'Uskrs (pravoslavni)'),
  ('2026/2027', 'IDSS_PREDSKOLSKA', date '2027-05-03', date '2027-05-03', 'NERADNI', 'Praznik rada'),
  ('2026/2027', 'IDSS_PREDSKOLSKA', date '2027-05-09', date '2027-05-09', 'VAZAN_DATUM', 'Majčin dan'),
  ('2026/2027', 'IDSS_PREDSKOLSKA', date '2027-05-14', date '2027-05-14', 'DOGADJAJ', 'Dan čitanja'),
  ('2026/2027', 'IDSS_PREDSKOLSKA', date '2027-05-16', date '2027-05-16', 'NERADNI', 'Kurban-bajram'),
  ('2026/2027', 'IDSS_PREDSKOLSKA', date '2027-05-17', date '2027-05-17', 'NERADNI', 'Kurban-bajram'),
  ('2026/2027', 'IDSS_PREDSKOLSKA', date '2027-06-04', date '2027-06-04', 'DOGADJAJ', 'Sportski dan'),
  ('2026/2027', 'IDSS_PREDSKOLSKA', date '2027-06-11', date '2027-06-11', 'DOGADJAJ', 'Ljetni festival (Summerfest)'),
  ('2026/2027', 'IDSS_PREDSKOLSKA', date '2027-07-12', date '2027-07-31', 'RASPUST', 'Ljetni raspust'),
  ('2026/2027', 'IMH', date '2026-09-18', date '2026-09-18', 'DOGADJAJ', 'Roditeljski sastanak'),
  ('2026/2027', 'IMH', date '2026-09-25', date '2026-09-25', 'NENASTAVNI', 'Stručno usavršavanje osoblja (bez djece)'),
  ('2026/2027', 'IMH', date '2026-10-31', date '2026-10-31', 'DOGADJAJ', 'Halloween'),
  ('2026/2027', 'IMH', date '2026-11-13', date '2026-11-13', 'DOGADJAJ', 'Laternenfest (povorka lampiona)'),
  ('2026/2027', 'IMH', date '2026-11-25', date '2026-11-25', 'NERADNI', 'Dan državnosti BiH'),
  ('2026/2027', 'IMH', date '2026-11-26', date '2026-11-26', 'DOGADJAJ', 'Dan zahvalnosti'),
  ('2026/2027', 'IMH', date '2026-12-17', date '2026-12-17', 'DOGADJAJ', 'Zimska priredba (jaslička grupa)'),
  ('2026/2027', 'IMH', date '2026-12-18', date '2026-12-18', 'DOGADJAJ', 'Zimska priredba (predškolci)'),
  ('2026/2027', 'IMH', date '2026-12-21', date '2027-01-03', 'RASPUST', 'Zimski raspust'),
  ('2026/2027', 'IMH', date '2026-12-25', date '2026-12-25', 'NERADNI', 'Božić (katolički)'),
  ('2026/2027', 'IMH', date '2027-01-01', date '2027-01-01', 'NERADNI', 'Nova godina'),
  ('2026/2027', 'IMH', date '2027-01-07', date '2027-01-07', 'VAZAN_DATUM', 'Božić (pravoslavni)'),
  ('2026/2027', 'IMH', date '2027-02-08', date '2027-02-08', 'DOGADJAJ', 'Karneval'),
  ('2026/2027', 'IMH', date '2027-03-01', date '2027-03-01', 'NERADNI', 'Dan nezavisnosti BiH'),
  ('2026/2027', 'IMH', date '2027-03-08', date '2027-03-08', 'VAZAN_DATUM', 'Dan žena'),
  ('2026/2027', 'IMH', date '2027-03-09', date '2027-03-09', 'NERADNI', 'Ramazanski bajram'),
  ('2026/2027', 'IMH', date '2027-03-28', date '2027-03-28', 'NERADNI', 'Uskrs (katolički)'),
  ('2026/2027', 'IMH', date '2027-03-29', date '2027-04-02', 'RASPUST', 'Proljetni raspust'),
  ('2026/2027', 'IMH', date '2027-04-16', date '2027-04-16', 'NENASTAVNI', 'Stručno usavršavanje osoblja (bez djece)'),
  ('2026/2027', 'IMH', date '2027-05-01', date '2027-05-01', 'NERADNI', 'Praznik rada'),
  ('2026/2027', 'IMH', date '2027-05-02', date '2027-05-02', 'NERADNI', 'Praznik rada'),
  ('2026/2027', 'IMH', date '2027-05-02', date '2027-05-02', 'NERADNI', 'Uskrs (pravoslavni)'),
  ('2026/2027', 'IMH', date '2027-05-03', date '2027-05-03', 'NERADNI', 'Praznik rada'),
  ('2026/2027', 'IMH', date '2027-05-09', date '2027-05-09', 'VAZAN_DATUM', 'Majčin dan'),
  ('2026/2027', 'IMH', date '2027-05-16', date '2027-05-16', 'NERADNI', 'Kurban-bajram'),
  ('2026/2027', 'IMH', date '2027-05-17', date '2027-05-17', 'NERADNI', 'Kurban-bajram'),
  ('2026/2027', 'IMH', date '2027-06-18', date '2027-06-18', 'DOGADJAJ', 'Ljetni festival (Summerfest)'),
  ('2026/2027', 'IMH', date '2027-07-12', date '2027-07-31', 'RASPUST', 'Ljetni raspust')
on conflict (ustanova, datum_od, vrsta, naziv) do nothing;

insert into lider.neradni_dani (datum, naziv) values
  (date '2026-11-25', 'Dan državnosti BiH'),
  (date '2026-12-25', 'Božić (katolički)'),
  (date '2027-01-01', 'Nova godina'),
  (date '2027-01-07', 'Božić (pravoslavni)'),
  (date '2027-03-01', 'Dan nezavisnosti BiH'),
  (date '2027-03-09', 'Ramazanski bajram'),
  (date '2027-03-28', 'Uskrs (katolički)'),
  (date '2027-05-01', 'Praznik rada'),
  (date '2027-05-02', 'Praznik rada, Uskrs (pravoslavni)'),
  (date '2027-05-03', 'Praznik rada'),
  (date '2027-05-16', 'Kurban-bajram'),
  (date '2027-05-17', 'Kurban-bajram')
on conflict (datum) do nothing;   -- postojeći unosi (i njihovi nazivi) ostaju kakvi jesu

notify pgrst, 'reload schema';
