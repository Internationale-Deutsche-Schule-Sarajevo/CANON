"""40_napad.py — napadi i prava pristupa (revizija 05.12.2026., PV-02, PV-03 / odluka D2).

Provjerava: neprijavljen pristup, tuđi prijavljeni račun (npr. pedagog/psiholog istog sistema),
neaktivan profil, admin (samo profil), zamjena uloga lider/direktor, direktan pristup šemi lider,
katalog prava (PUBLIC, search_path, SECURITY DEFINER). Samo sintetički podaci.
Pokretanje: python tests/40_napad.py   (postavke baze: vidi tests/lib.py)
"""
import os, sys, uuid
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lib import T, reset, korisnik, rpc, poziv, sql, J, potpun_sadrzaj

t = T()
reset()
LI = korisnik('lider@primjer.invalid', 'Lider Test', 'lider')
DI = korisnik('direktor@primjer.invalid', 'Direktor Test', 'direktor')
AD = korisnik('admin@primjer.invalid', 'Admin Test', 'admin')
NE = korisnik('neaktivan@primjer.invalid', 'Neaktivan Test', 'lider')
sql(f"update lider.profili set aktivan = false where id = '{NE}'")
STR = korisnik('pedagog@primjer.invalid')   # prijavljen račun istog sistema, bez profila u Pedagoškom vodstvu
G, M = 2027, 1

# sintetički podaci koje napadač pokušava pročitati ili promijeniti
r, _ = rpc(LI, 'idss_pv_spremi_nacrt', p_godina=G, p_mjesec=M, p_sadrzaj=J(potpun_sadrzaj()), p_revizija=None, p_zahtjev=None)
r, _ = rpc(LI, 'idss_pv_podnesi', p_godina=G, p_mjesec=M, p_revizija=r['revizija'], p_zahtjev=None)
t.check(r and r.get('ok'), 'priprema: lider podnosi izvještaj', r)
AK, _ = rpc(LI, 'idss_pv_registar_upis', p_tabela='aktivnosti', p_podatak=J({'godina': G, 'mjesec': M, 'naslov': 'Sintetička aktivnost'}))
rpc(LI, 'idss_pv_registar_upis', p_tabela='mentorske_sesije', p_podatak=J({'datum': '2027-01-10', 'trajanje_min': 45, 'tema': 'Sintetička tema'}))
rpc(LI, 'idss_pv_registar_upis', p_tabela='kpi_rezultati', p_podatak=J({'kod': 'OPAZANJA', 'ustanova': 'IDSS', 'godina': G, 'mjesec': M, 'stvarno': 3}))
STANJE = sql("select md5(string_agg(to_jsonb(i)::text, '')) from (select * from lider.izvjestaji order by id) i")
ZAPISA = sql("select (select count(*) from lider.aktivnosti) + (select count(*) from lider.mentorske_sesije) + (select count(*) from lider.kpi_rezultati)")

SVE = [
    ('idss_pv_profil', {}),
    ('idss_pv_pocetna', dict(p_godina=G, p_mjesec=M)),
    ('idss_pv_izvjestaj', dict(p_godina=G, p_mjesec=M)),
    ('idss_pv_registar', dict(p_tabela='mentorske_sesije', p_godina=None, p_mjesec=None)),
    ('idss_pv_spremi_nacrt', dict(p_godina=G, p_mjesec=2, p_sadrzaj=J({}), p_revizija=None, p_zahtjev=None)),
    ('idss_pv_podnesi', dict(p_godina=G, p_mjesec=M, p_revizija=1, p_zahtjev=None)),
    ('idss_pv_vrati', dict(p_godina=G, p_mjesec=M, p_napomena='Napad: vraćanje izvještaja')),
    ('idss_pv_odobri', dict(p_godina=G, p_mjesec=M, p_ocjena=10)),
    ('idss_pv_zakljucaj', dict(p_godina=G, p_mjesec=M)),
    ('idss_pv_registar_upis', dict(p_tabela='aktivnosti', p_podatak=J({'godina': G, 'mjesec': M, 'naslov': 'Napad'}))),
    ('idss_pv_registar_brisi', dict(p_tabela='aktivnosti', p_id=AK['id'], p_razlog='Napad brisanjem')),
]
REGISTRI = ['aktivnosti', 'kpi_rezultati', 'mentorske_sesije', 'radionice', 'potencijali', 'tranzicije_koraci', 'preporuke', 'rizici', 'pregledi']

# ---------- 1. neprijavljen (anon): nijedna ulazna tačka ----------
for fn, kw in SVE:
    r, e = rpc(None, fn, role='anon', **kw)
    t.check(r is None and 'permission denied' in (e or ''), f'anon: {fn} odbijen', (r, e))

# ---------- 2. tuđi prijavljen račun i neaktivan profil: NEOVLASTEN svuda ----------
for ime, sub in (('račun bez profila', STR), ('neaktivan profil', NE)):
    for fn, kw in SVE:
        r, e = rpc(sub, fn, **kw)
        t.check(r is not None and r.get('ok') is False and r.get('kod') == 'NEOVLASTEN', f'{ime}: {fn} → NEOVLASTEN', (r, e))
    for tab in REGISTRI:
        r, _ = rpc(sub, 'idss_pv_registar', p_tabela=tab, p_godina=None, p_mjesec=None)
        t.check(r and r.get('kod') == 'NEOVLASTEN', f'{ime}: registar {tab} zatvoren')

# ---------- 3. admin (odluka D2): samo profil ----------
r, _ = rpc(AD, 'idss_pv_profil')
t.check(r and r.get('ok') and r['profil']['uloga'] == 'admin', 'admin: profil (tehničke postavke) dostupan')
for fn, kw in SVE[1:]:
    r, e = rpc(AD, fn, **kw)
    t.check(r is not None and r.get('kod') == 'NEOVLASTEN', f'admin: {fn} → NEOVLASTEN', (r, e))
for tab in REGISTRI:
    r, _ = rpc(AD, 'idss_pv_registar', p_tabela=tab, p_godina=None, p_mjesec=None)
    t.check(r and r.get('kod') == 'NEOVLASTEN' and 'podaci' not in r, f'admin: registar {tab} zatvoren')

# ---------- 4. zamjena uloga ----------
for fn, kw in [('idss_pv_spremi_nacrt', dict(p_godina=G, p_mjesec=3, p_sadrzaj=J([]), p_revizija=None, p_zahtjev=None)),
               ('idss_pv_podnesi', dict(p_godina=G, p_mjesec=M, p_revizija=999, p_zahtjev=None)),
               ('idss_pv_registar_upis', dict(p_tabela='nepostojeca', p_podatak=J({'opis': 'Direktor upisuje'}))),
               ('idss_pv_registar_brisi', dict(p_tabela='aktivnosti', p_id=AK['id'], p_razlog=''))]:
    # 006 (odluka 05.12.2026.): direktor ima sva prava — provjera uloge prolazi (poziv bez izmjene podataka)
    r, _ = rpc(DI, fn, **kw)
    t.check(r and r.get('kod') != 'NEOVLASTEN', f'direktor smije: {fn}', r)
for fn, kw in [('idss_pv_vrati', dict(p_godina=G, p_mjesec=M, p_napomena='Lider sam sebi vraća')),
               ('idss_pv_odobri', dict(p_godina=G, p_mjesec=M, p_ocjena=10)),
               ('idss_pv_zakljucaj', dict(p_godina=G, p_mjesec=M))]:
    r, _ = rpc(LI, fn, **kw)
    t.check(r and r.get('kod') == 'NEOVLASTEN', f'lider ne smije: {fn}', r)
r, _ = rpc(LI, 'idss_pv_registar', p_tabela="aktivnosti'; drop table lider.izvjestaji; --", p_godina=None, p_mjesec=None)
t.check(r and r.get('kod') == 'TABELA', 'nepoznata tabela (pokušaj ubacivanja SQL-a) odbijena')
r, _ = rpc(LI, 'idss_pv_registar_upis', p_tabela='profili', p_podatak=J({'id': LI, 'uloga': 'direktor'}))
t.check(r and r.get('kod') == 'TABELA', 'upis u profile nije moguć')
r, _ = rpc(LI, 'idss_pv_registar_brisi', p_tabela='izvjestaji', p_id=str(uuid.uuid4()), p_razlog='Brisanje izvještaja')
t.check(r and r.get('kod') == 'TABELA', 'brisanje izvještaja nije moguće')

# ---------- 5. direktan pristup šemi lider (zaobilaženje ulaznih tačaka) ----------
for uloga, sub in (('authenticated', STR), ('authenticated', LI), ('anon', None)):
    for izraz in ['lider.idss_pv_obracun(2027, 1)', 'lider.idss_pv_profil()', 'lider.idss_pv_validiraj(\'{}\'::jsonb)',
                  'lider.trenutna_uloga()', "lider.idss_pv_dodaj_profil('pedagog@primjer.invalid', 'Napad', 'direktor', current_date)",
                  '(select count(*) from lider.izvjestaji)', '(select count(*) from lider.mentorske_sesije)']:
        out, e = poziv(sub, izraz, role=uloga)
        t.check(out is None and 'permission denied' in (e or ''), f'{uloga}{" (lider)" if sub == LI else ""}: {izraz.split("(")[0]} zatvoreno', (out, e))
out, e = poziv(STR, "public.idss_pv_obracun(2027, 1)")
t.check(out is None, 'obračun KPI nema javnu ulaznu tačku', out)
out, e = poziv(STR, "public.idss_pv_validiraj('{}'::jsonb)")
t.check(out is None, 'validacija nema javnu ulaznu tačku', out)

# ---------- 6. podaci nepromijenjeni nakon svih napada ----------
t.check(sql("select md5(string_agg(to_jsonb(i)::text, '')) from (select * from lider.izvjestaji order by id) i") == STANJE, 'izvještaj nepromijenjen nakon napada')
t.check(sql("select (select count(*) from lider.aktivnosti) + (select count(*) from lider.mentorske_sesije) + (select count(*) from lider.kpi_rezultati)") == ZAPISA, 'registri nepromijenjeni nakon napada')
t.check(sql("select string_agg(uloga, ',' order by uloga) from lider.profili") == 'admin,direktor,lider,lider', 'profili nepromijenjeni (nema eskalacije uloge)')

# ---------- 7. katalog prava ----------
t.check(sql("""select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
               where n.nspname = 'lider' and (has_function_privilege('anon', p.oid, 'execute')
                 or has_function_privilege('authenticated', p.oid, 'execute')
                 or p.proacl is null or exists (select 1 from aclexplode(p.proacl) x where x.grantee = 0))""") == '0',
        'nijedna funkcija šeme lider nije izvršiva za anon/authenticated/PUBLIC')
t.check(sql("select has_schema_privilege('authenticated', 'lider', 'usage') or has_schema_privilege('anon', 'lider', 'usage')") == 'f',
        'šema lider zatvorena za klijentske uloge')
t.check(sql("""select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
               where n.nspname = 'lider' and not coalesce(p.proconfig, '{}') @> array['search_path=lider, pg_temp']""") == '0',
        'sve funkcije šeme lider: search_path = lider, pg_temp', sql("""select string_agg(p.proname||':'||coalesce(array_to_string(p.proconfig,';'),'-'), ' ') from pg_proc p join pg_namespace n on n.oid = p.pronamespace
               where n.nspname = 'lider' and not coalesce(p.proconfig, '{}') @> array['search_path=lider, pg_temp']"""))
JAVNE = sql("""select count(*) || '/' || count(*) filter (where p.prosecdef and p.proconfig @> array['search_path=""']
                 and not has_function_privilege('anon', p.oid, 'execute') and has_function_privilege('authenticated', p.oid, 'execute')
                 and not exists (select 1 from aclexplode(p.proacl) x where x.grantee = 0))
               from pg_proc p join pg_namespace n on n.oid = p.pronamespace
               where n.nspname = 'public' and p.proname like 'idss\\_pv\\_%'""")
t.check(JAVNE == '12/12', '12 javnih ulaznih tačaka (008: idss_pv_kalendar): SECURITY DEFINER, prazan search_path, samo authenticated', JAVNE)
t.check(sql("select count(*) from pg_class c join pg_namespace n on n.oid = c.relnamespace where n.nspname = 'lider' and c.relkind = 'r' and not c.relrowsecurity") == '0',
        'RLS uključen na svim tabelama')

sys.exit(1 if t.kraj('40_napad') else 0)
