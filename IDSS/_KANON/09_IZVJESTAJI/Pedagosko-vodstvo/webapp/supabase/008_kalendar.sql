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
