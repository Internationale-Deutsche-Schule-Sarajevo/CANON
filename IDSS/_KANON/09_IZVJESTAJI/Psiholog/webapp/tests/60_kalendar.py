"""60_kalendar.py — školski kalendar 2026/2027 (dio 06_kalendar.sql) i zaštita od TRUNCATE (dio 07_zastita.sql).
Pristup po ulogama, sadržaj (IDSS + predškolska grupa, bez vrtića IMH), neradni dani i rokovi, ponovno pokretanje.
Samo sintetički podaci, lokalna baza. Pokretanje: python tests/60_kalendar.py
"""
import os, sys, uuid
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lib import T, reset, rpc, sql, psql, OVDJE

t = T()
reset()
PS, DI, ST = [str(uuid.uuid4()) for _ in range(3)]
sql(f"""insert into auth.users(id,email) values ('{PS}','psiholog@primjer.invalid'),('{DI}','direktor@primjer.invalid'),('{ST}','stranac@primjer.invalid');
select psih.dodaj_profil('psiholog@primjer.invalid','Psiholog Test','psiholog',date '2026-09-01',null);
select psih.dodaj_profil('direktor@primjer.invalid','Direktor Test','direktor',date '2026-09-01',null);""")
D = '2026-12-05'

r, e = rpc(PS, 'idss_psih_kalendar', D)
t.check(r and r.get('ok'), 'psiholog čita školski kalendar', e)
st = (r or {}).get('stavke', [])
t.check(len(st) == 74, 'kalendar ima 74 stavke (IDSS + predškolska grupa)', len(st))
t.check({s['ustanova'] for s in st} == {'IDSS', 'IDSS_PREDSKOLSKA'}, 'samo IDSS i predškolska grupa, bez vrtića IMH')
t.check(any(s['naziv'] == 'Zimski raspust' and s['od'] == '2026-12-21' and s['ustanova'] == 'IDSS' for s in st), 'zimski raspust od 21. 12. 2026.')
t.check(all(s['od'] <= s['do'] for s in st), 'svaka stavka: od <= do')
t.check([s['od'] for s in st] == sorted(s['od'] for s in st), 'stavke su poredane po datumu')
t.check((r or {}).get('danas') == D, 'kalendar vraća današnji datum servera', (r or {}).get('danas'))
r, e = rpc(DI, 'idss_psih_kalendar', D)
t.check(r and r.get('ok'), 'direktor čita školski kalendar', e)
r, e = rpc(ST, 'idss_psih_kalendar', D)
t.check(r and r.get('kod') == 'NEOVLASTEN', 'račun bez profila ne čita kalendar', r or e)
r, e = rpc(None, 'idss_psih_kalendar', D)
t.check(r and r.get('kod') == 'NEOVLASTEN', 'neprijavljen (authenticated bez korisnika) ne čita kalendar', r or e)
r, e = rpc(PS, 'idss_psih_kalendar', D, role='anon')
t.check(r is None and 'permission denied' in (e or ''), 'anonimni ne poziva idss_psih_kalendar', e)
for rola in ('anon', 'authenticated'):
    out = sql(f'set role {rola}; select count(*) from psih.kalendar;')
    t.check('permission denied' in out, f'{rola} ne čita tabelu kalendara direktno', out[:100])
t.check(sql("select relrowsecurity from pg_class where oid = 'psih.kalendar'::regclass") == 't', 'RLS uključen na tabeli kalendara')

# neradni dani i rokovi: neradni su samo praznici
t.check(sql("select count(*) from psih.neradni_dani where datum between '2026-09-01' and '2027-08-31'") >= '12', 'svih 12 praznika upisano')
for d, ocek, naziv in [('2027-03-01', 'f', 'Dan nezavisnosti'), ('2026-12-25', 'f', 'Božić'), ('2027-05-17', 'f', 'Kurban-bajram'),
                       ('2026-12-28', 't', 'zimski raspust je radni dan za osoblje'), ('2026-10-19', 't', 'jesenji raspust je radni dan'),
                       ('2026-09-25', 't', 'stručno usavršavanje je radni dan')]:
    t.check(sql(f"select psih.radni_dan(date '{d}')") == ocek, f'{d}: {naziv}')

# ponovno pokretanje ne mijenja postojeće podatke
sql("update psih.neradni_dani set naziv = 'Naziv koji je unio direktor' where datum = '2026-11-25'")
rc, out, err = psql(open(os.path.join(OVDJE, '..', 'supabase', 'dijelovi', '06_kalendar.sql'), encoding='utf-8').read())
t.check(rc == 0, 'ponovno pokretanje 06_kalendar.sql bez greške', err[:200])
t.check(sql("select naziv from psih.neradni_dani where datum = '2026-11-25'") == 'Naziv koji je unio direktor', 'postojeći naziv neradnog dana nije prepisan')
t.check(sql('select count(*) from psih.kalendar') == '74', 'ponovno pokretanje ne udvostručuje stavke')

# N-4: TRUNCATE traga, snimaka i izvještaja odbijen (i vlasniku baze)
for tab in ('psih.revizorski_trag', 'psih.izvjestaj_snimci', 'psih.izvjestaji'):
    out = sql(f'begin; truncate {tab} cascade; rollback;')
    t.check(out.startswith('ERR:'), f'TRUNCATE {tab} odbijen', out[:150])

sys.exit(t.kraj('60_kalendar'))
