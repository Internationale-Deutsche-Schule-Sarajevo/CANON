-- =====================================================================
-- 10_tok.sql — workflow / calendar assertions for the "lider" schema.
-- Run as database owner (Supabase SQL editor or psql) AFTER applying
-- supabase/ALL_001-005.sql (test baza: tests/00_okvir.sql). Read-only except a rolled-back transaction.
-- =====================================================================

-- ---------- assert helper ----------
create or replace function pg_temp.assert(p_uslov boolean, p_poruka text)
returns void language plpgsql as $$
begin
  if not p_uslov then raise exception 'ASSERT FAILED: %', p_poruka; end if;
end $$;

-- ---------- schema presence ----------
do $$
declare v int;
begin
  select count(*) into v from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'lider'
     and p.proname in ('radi_dan','rok_podnosenja','dodaj_radne_dane','trenutna_uloga',
                       'idss_pv_profil','idss_pv_pocetna','idss_pv_izvjestaj','idss_pv_spremi_nacrt',
                       'idss_pv_validiraj','idss_pv_podnesi','idss_pv_vrati','idss_pv_odobri',
                       'idss_pv_zakljucaj','idss_pv_registar','idss_pv_registar_upis',
                       'idss_pv_registar_brisi','idss_pv_obracun','idss_pv_dodaj_profil');
  perform pg_temp.assert(v = 18, 'ocekivano 18 funkcija u schemi lider, nadeno ' || v);
end $$;

do $$
declare v int;
begin
  select count(*) into v from pg_tables where schemaname = 'lider';
  perform pg_temp.assert(v = 18, 'ocekivano 18 tabela u schemi lider (008: kalendar), nadeno ' || v);

  select count(*) into v from pg_class c join pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'lider' and c.relkind = 'r' and not c.relrowsecurity;
  perform pg_temp.assert(v = 0, 'RLS mora biti ukljucen na svim tabelama schemi lider');
end $$;

do $$
declare v int;
begin
  select count(*) into v from lider.kpi_definicije;
  perform pg_temp.assert(v = 17, 'ocekivano 17 seed KPI definicija, nadeno ' || v);
end $$;

-- ---------- calendar logic (DEC-05) ----------
do $$
begin
  perform pg_temp.assert(not lider.radi_dan(date '2026-01-04'), 'nedjelja nije radni dan');
  perform pg_temp.assert(not lider.radi_dan(date '2026-01-03'), 'subota nije radni dan');
  perform pg_temp.assert(lider.radi_dan(date '2026-01-05'), 'ponedjeljak je radni dan');
end $$;

-- rok: 5. dan sljedeceg mjeseca, pomjeren na prvi radni dan
do $$
begin
  perform pg_temp.assert(lider.rok_podnosenja(2026, 1) = date '2026-02-05',
    'rok za januar 2026 je 5. februar (cetvrtak)');
  perform pg_temp.assert(lider.rok_podnosenja(2026, 10) >= date '2026-11-05',
    'rok za oktobar 2026 je najmanje 5. novembar');
end $$;

-- dodaj_radne_dane: 3 radna dana preskace vikend
do $$
begin
  perform pg_temp.assert(lider.dodaj_radne_dane(date '2026-01-05', 3) = date '2026-01-08',
    'ponedjeljak + 3 radna dana = cetvrtak');
  perform pg_temp.assert(lider.dodaj_radne_dane(date '2026-01-08', 1) = date '2026-01-09',
    'petak... cetvrtak + 1 radni dan = petak');
  perform pg_temp.assert(lider.dodaj_radne_dane(date '2026-01-09', 1) = date '2026-01-12',
    'petak + 1 radni dan = ponedjeljak (vikend preskocen)');
end $$;

-- neradni_dani utjecu na rok (transakcija se ponistava)
begin;
  insert into lider.neradni_dani (datum, naziv) values (date '2026-02-05', 'TEST praznik');
  do $$
  begin
    perform pg_temp.assert(lider.rok_podnosenja(2026, 1) = date '2026-02-06',
      'kad je 5. februar neradni, rok se pomjera na 6. februar');
  end $$;
rollback;

select '10_tok.sql: SVE ASERCIJE PROSLE' as rezultat;
