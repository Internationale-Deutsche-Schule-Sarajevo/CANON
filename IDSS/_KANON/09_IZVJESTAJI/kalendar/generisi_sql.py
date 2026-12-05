"""Iz kalendar_<godina>.json piše SQL za sve tri aplikacije (odluka direktora, 05.12.2026.).

  Pedagog            → Pedagog/webapp/supabase/005_kalendar.sql            (IDSS + IDSS predškolska grupa)
  Psiholog           → Psiholog/webapp/supabase/dijelovi/06_kalendar.sql   (IDSS + IDSS predškolska grupa)
  Pedagoško vodstvo  → Pedagosko-vodstvo/webapp/supabase/008_kalendar.sql  (IDSS + predškolska grupa + IMH)

Svaka aplikacija dobija:
  * tabelu kalendara u svojoj šemi (RLS, bez prava za klijente) i čitanje samo kroz RPC funkciju;
  * stavke kalendara (upis „on conflict do nothing“: postojeći podaci se ne mijenjaju);
  * neradne dane (vrsta NERADNI) u tabelu neradni_dani, od kojih zavise rokovi predaje i dopune.
Upotreba: python generisi_sql.py [kalendar_2026_2027.json]
"""
import datetime
import json
import os
import sys

OVDJE = os.path.dirname(os.path.abspath(__file__))
KORIJEN = os.path.dirname(OVDJE)
VRSTE = ('NERADNI', 'RASPUST', 'DOGADJAJ', 'PROJEKT', 'NENASTAVNI', 'VAZAN_DATUM')


def q(s):
    return "'" + str(s).replace("'", "''") + "'"


def stavke_sql(tabela, stavke, godina):
    redovi = [f"  ({q(godina)}, {q(s['ustanova'])}, date {q(s['od'])}, date {q(s['do'])}, {q(s['vrsta'])}, {q(s['naziv'])})"
              for s in stavke]
    return (f"insert into {tabela} (skolska_godina, ustanova, datum_od, datum_do, vrsta, naziv) values\n"
            + ',\n'.join(redovi) + "\non conflict (ustanova, datum_od, vrsta, naziv) do nothing;\n")


def neradni_sql(tabela, stavke):
    dani = {}
    for s in stavke:
        if s['vrsta'] != 'NERADNI':
            continue
        d = datetime.date.fromisoformat(s['od'])
        while d <= datetime.date.fromisoformat(s['do']):
            dani.setdefault(d, [])
            if s['naziv'] not in dani[d]:
                dani[d].append(s['naziv'])
            d += datetime.timedelta(1)
    redovi = [f"  (date {q(d.isoformat())}, {q(', '.join(n))})" for d, n in sorted(dani.items())]
    return (f"insert into {tabela} (datum, naziv) values\n" + ',\n'.join(redovi)
            + "\non conflict (datum) do nothing;   -- postojeći unosi (i njihovi nazivi) ostaju kakvi jesu\n"), len(dani)


def tabela_sql(tabela, revoke_od):
    return f"""create table if not exists {tabela} (
  id             bigint generated always as identity primary key,
  skolska_godina text not null check (skolska_godina ~ '^[0-9]{{4}}/[0-9]{{4}}$'),
  ustanova       text not null check (ustanova in ('IDSS', 'IDSS_PREDSKOLSKA', 'IMH')),
  datum_od       date not null,
  datum_do       date not null,
  vrsta          text not null check (vrsta in ({', '.join(q(v) for v in VRSTE)})),
  naziv          text not null check (char_length(btrim(naziv)) between 2 and 160),
  check (datum_do >= datum_od and datum_do - datum_od <= 120),
  unique (ustanova, datum_od, vrsta, naziv)
);
alter table {tabela} enable row level security;
revoke all on table {tabela} from {revoke_od};
"""


def citanje(tabela):
    return f"""coalesce((select jsonb_agg(jsonb_build_object('ustanova', kal.ustanova, 'od', kal.datum_od, 'do', kal.datum_do,
             'vrsta', kal.vrsta, 'naziv', kal.naziv, 'skolska_godina', kal.skolska_godina)
             order by kal.datum_od, kal.datum_do, kal.ustanova, kal.vrsta, kal.naziv) from {tabela} kal), '[]'::jsonb)"""


ZAGLAVLJE = """-- =====================================================================
-- {naslov}
-- Školski kalendar {godina} (izvor: {izvor}), generisano: kalendar/generisi_sql.py — ne uređivati ručno.
-- Ustanove: {ustanove}.
-- * tabela {tabela}: svi datumi kalendara (praznici, raspusti, događaji, projekti, važni datumi);
--   čitanje isključivo kroz RPC {rpc}() za korisnike s profilom u ovoj aplikaciji;
-- * neradni dani ({n_neradnih}) upisuju se u {neradni}; od njih zavise rokovi predaje i dopune.
--   Prema odluci direktora neradni su samo praznici; raspusti i „Staff Training“ nisu.
-- Samo dodaje podatke (on conflict do nothing); postojeće podatke ne mijenja. Idempotentno.
-- Povrat: {povrat}
-- =====================================================================
"""


def pisi(putanja, tekst):
    with open(putanja, 'w', encoding='utf-8', newline='\n') as h:
        h.write(tekst)
    print('OK', os.path.relpath(putanja, KORIJEN), len(tekst.encode('utf-8')), 'bajtova')


def main(json_put):
    K = json.load(open(json_put, encoding='utf-8'))
    godina, izvor = K['skolska_godina'], K['izvor']
    idss = [s for s in K['stavke'] if s['ustanova'] in ('IDSS', 'IDSS_PREDSKOLSKA')]
    sve = K['stavke']

    # ---------------- Pedagog (šema public + interno) ----------------
    ner, n = neradni_sql('public.neradni_dani', idss)
    pisi(os.path.join(KORIJEN, 'Pedagog/webapp/supabase/005_kalendar.sql'),
         ZAGLAVLJE.format(naslov='IDSS Pedagog — Mjesečni izvještaj :: 005_kalendar.sql', godina=godina, izvor=izvor,
                          ustanove='IDSS osnovna škola, IDSS predškolska grupa', tabela='public.kalendar', rpc='public.idss_kalendar',
                          n_neradnih=n, neradni='public.neradni_dani',
                          povrat='drop function public.idss_kalendar(); drop table public.kalendar; (neradni dani ostaju — brišu se samo uz odobrenje)')
         + '\n' + tabela_sql('public.kalendar', 'public, anon, authenticated') + f"""
create or replace function public.idss_kalendar() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare k public.profili := interno.korisnik();
begin
  if k.id is null then return interno.greska('NEOVLASTEN', 'Ovaj račun nema pristup sistemu IDSS Pedagog.'); end if;
  return jsonb_build_object('ok', true, 'danas', interno.danas(), 'stavke', {citanje('public.kalendar')});
end $$;
revoke all on function public.idss_kalendar() from public, anon;
grant execute on function public.idss_kalendar() to authenticated;

""" + stavke_sql('public.kalendar', idss, godina) + '\n' + ner + "\nnotify pgrst, 'reload schema';\n")

    # ---------------- Psiholog (šema psih) ----------------
    ner, n = neradni_sql('psih.neradni_dani', idss)
    pisi(os.path.join(KORIJEN, 'Psiholog/webapp/supabase/dijelovi/06_kalendar.sql'),
         ZAGLAVLJE.format(naslov='IDSS Psiholog — 06_kalendar.sql (dio PSIH_1_BAZA.sql; za postojeću bazu pokreće se samostalno)',
                          godina=godina, izvor=izvor, ustanove='IDSS osnovna škola, IDSS predškolska grupa', tabela='psih.kalendar',
                          rpc='public.idss_psih_kalendar', n_neradnih=n, neradni='psih.neradni_dani',
                          povrat='drop function public.idss_psih_kalendar(); drop table psih.kalendar; (neradni dani ostaju — brišu se samo uz odobrenje)')
         + '\n' + tabela_sql('psih.kalendar', 'public') + f"""
create or replace function public.idss_psih_kalendar() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare p psih.profili;
begin
  p := psih.korisnik();
  if p.id is null then
    return psih.greska('NEOVLASTEN', 'Ovaj račun nema pristup aplikaciji IDSS Psiholog. Obratite se upravi škole.');
  end if;
  return jsonb_build_object('ok', true, 'danas', psih.danas(), 'stavke', {citanje('psih.kalendar')});
end $$;
revoke all on function public.idss_psih_kalendar() from public;
do $$ begin
  if exists (select 1 from pg_roles where rolname = 'anon') then revoke all on function public.idss_psih_kalendar() from anon; end if;
  if exists (select 1 from pg_roles where rolname = 'authenticated') then
    grant execute on function public.idss_psih_kalendar() to authenticated;
    revoke all on table psih.kalendar from authenticated;
  end if;
end $$;

""" + stavke_sql('psih.kalendar', idss, godina) + '\n' + ner + "\nnotify pgrst, 'reload schema';\n")

    # ---------------- Pedagoško vodstvo (šema lider) ----------------
    ner, n = neradni_sql('lider.neradni_dani', sve)
    pisi(os.path.join(KORIJEN, 'Pedagosko-vodstvo/webapp/supabase/008_kalendar.sql'),
         ZAGLAVLJE.format(naslov='IDSS Pedagoško vodstvo — 008_kalendar.sql (pokreće se POSLIJE 001–007)', godina=godina, izvor=izvor,
                          ustanove='IDSS osnovna škola, IDSS predškolska grupa, vrtić IMH', tabela='lider.kalendar',
                          rpc='public.idss_pv_kalendar', n_neradnih=n, neradni='lider.neradni_dani',
                          povrat='supabase/008_povrat.sql (neradni dani ostaju — brišu se samo uz odobrenje)')
         + '\n' + tabela_sql('lider.kalendar', 'public, anon, authenticated') + f"""
create or replace function lider.idss_pv_kalendar() returns jsonb
language plpgsql stable security definer set search_path = lider, pg_temp as $$
begin
  if lider.trenutna_uloga() is null then
    return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Pristup nije dozvoljen.');
  end if;
  return jsonb_build_object('ok', true, 'danas', (now() at time zone 'Europe/Sarajevo')::date,
                            'stavke', {citanje('lider.kalendar')});
end $$;
revoke all on function lider.idss_pv_kalendar() from public, anon, authenticated;

create or replace function public.idss_pv_kalendar()
returns jsonb language sql stable security definer set search_path = '' as
$$ select lider.idss_pv_kalendar(); $$;
revoke all on function public.idss_pv_kalendar() from public, anon;
grant execute on function public.idss_pv_kalendar() to authenticated;

""" + stavke_sql('lider.kalendar', sve, godina) + '\n' + ner + "\nnotify pgrst, 'reload schema';\n")


if __name__ == '__main__':
    main(sys.argv[1] if len(sys.argv) > 1 else os.path.join(OVDJE, 'kalendar_2026_2027.json'))
