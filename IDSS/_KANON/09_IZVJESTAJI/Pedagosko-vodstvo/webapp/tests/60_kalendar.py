"""60_kalendar.py — školski kalendar 2026/2027 (migracija 008): IDSS, IDSS predškolska grupa i vrtić IMH.
Pristup po ulogama, sadržaj, neradni dani i rokovi, ponovno pokretanje, povrat (008_povrat.sql).
Samo sintetički podaci, lokalna baza. Pokretanje: python tests/60_kalendar.py
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lib import T, reset, korisnik, rpc, sql, psql

OVDJE = os.path.dirname(os.path.abspath(__file__))
t = T()
reset()
LI = korisnik('lider@primjer.invalid', 'Lider Test', 'lider')
DI = korisnik('direktor@primjer.invalid', 'Direktor Test', 'direktor')
ST = korisnik('stranac@primjer.invalid')

r, e = rpc(LI, 'idss_pv_kalendar')
t.check(r and r.get('ok'), 'lider čita školski kalendar', e)
st = (r or {}).get('stavke', [])
t.check(len(st) == 102, 'kalendar ima 102 stavke (sva tri kalendara)', len(st))
t.check({s['ustanova'] for s in st} == {'IDSS', 'IDSS_PREDSKOLSKA', 'IMH'}, 'sadrži IDSS, predškolsku grupu i vrtić IMH')
for ust, broj in (('IDSS', None), ('IDSS_PREDSKOLSKA', None), ('IMH', 28)):
    n = sum(1 for s in st if s['ustanova'] == ust)
    t.check(n > 0 and (broj is None or n == broj), f'{ust}: {n} stavki', n)
t.check(any(s['ustanova'] == 'IMH' and s['naziv'] == 'Ljetni raspust' and s['od'] == '2027-07-12' for s in st), 'IMH: ljetni raspust od 12. 7. 2027.')
t.check(all(s['od'] <= s['do'] for s in st), 'svaka stavka: od <= do')
t.check([s['od'] for s in st] == sorted(s['od'] for s in st), 'stavke su poredane po datumu')
r, e = rpc(DI, 'idss_pv_kalendar')
t.check(r and r.get('ok') and len(r.get('stavke', [])) == 102, 'direktor čita školski kalendar', e)
r, e = rpc(ST, 'idss_pv_kalendar')
t.check(r and r.get('kod') == 'NEOVLASTEN', 'račun bez profila ne čita kalendar', r or e)
r, e = rpc(None, 'idss_pv_kalendar')
t.check(r and r.get('kod') == 'NEOVLASTEN', 'neprijavljen ne čita kalendar', r or e)
r, e = rpc(LI, 'idss_pv_kalendar', role='anon')
t.check(r is None and 'permission denied' in (e or ''), 'anonimni ne poziva idss_pv_kalendar', e)
r, e = rpc(LI, 'idss_pv_kalendar', shema='lider')
t.check(r is None and 'permission denied' in (e or ''), 'unutrašnja funkcija lider.idss_pv_kalendar nije dostupna klijentu', e)
for rola in ('anon', 'authenticated'):
    out = sql(f'set role {rola}; select count(*) from lider.kalendar;')
    t.check('permission denied' in out, f'{rola} ne čita tabelu kalendara direktno', out[:100])
t.check(sql("select relrowsecurity from pg_class where oid = 'lider.kalendar'::regclass") == 't', 'RLS uključen na tabeli kalendara')

# neradni dani i rokovi: neradni su samo praznici
t.check(sql("select count(*) from lider.neradni_dani where datum between '2026-09-01' and '2027-08-31'") == '12', '12 praznika u školskoj godini')
for d, ocek, naziv in [('2027-03-01', 'f', 'Dan nezavisnosti'), ('2026-12-25', 'f', 'Božić'), ('2027-03-09', 'f', 'Ramazanski bajram'),
                       ('2026-12-28', 't', 'zimski raspust je radni dan za osoblje'), ('2027-04-16', 't', 'stručno usavršavanje je radni dan')]:
    t.check(sql(f"select lider.radi_dan(date '{d}')") == ocek, f'{d}: {naziv}')
t.check(sql('select lider.rok_podnosenja(2026, 11)') == '2026-12-07', 'rok za novembar: 7. 12. 2026.')

# ponovno pokretanje ne mijenja postojeće podatke
sql("update lider.neradni_dani set naziv = 'Naziv koji je unio direktor' where datum = '2026-11-25'")
mig = open(os.path.join(OVDJE, '..', 'supabase', '008_kalendar.sql'), encoding='utf-8').read()
rc, out, err = psql(mig)
t.check(rc == 0, 'ponovno pokretanje 008 bez greške', err[:200])
t.check(sql("select naziv from lider.neradni_dani where datum = '2026-11-25'") == 'Naziv koji je unio direktor', 'postojeći naziv neradnog dana nije prepisan')
t.check(sql('select count(*) from lider.kalendar') == '102', 'ponovno pokretanje ne udvostručuje stavke')

# povrat: uklanja tabelu i funkcije, neradni dani ostaju; zatim se 008 ponovo primjenjuje
rc, out, err = psql(open(os.path.join(OVDJE, '..', 'supabase', '008_povrat.sql'), encoding='utf-8').read())
t.check(rc == 0 and sql("select to_regclass('lider.kalendar') is null and to_regprocedure('public.idss_pv_kalendar()') is null") == 't',
        'povrat uklanja tabelu i funkcije kalendara', err[:200])
t.check(sql("select count(*) from lider.neradni_dani where datum between '2026-09-01' and '2027-08-31'") == '12', 'povrat ne briše neradne dane')
rc, out, err = psql(mig)
t.check(rc == 0 and rpc(LI, 'idss_pv_kalendar')[0].get('ok'), '008 se ponovo primjenjuje poslije povrata', err[:200])

sys.exit(t.kraj('60_kalendar'))
