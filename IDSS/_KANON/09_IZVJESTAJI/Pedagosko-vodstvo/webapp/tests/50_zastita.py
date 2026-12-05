"""50_zastita.py — migracija 007 (paket A, 05.12.2026.): nepromjenjivost u bazi, veličina i provjera unosa.

S-1  trag, snimci i odobren/zaključan izvještaj ne mogu se prepraviti ni direktnim SQL-om (kao vlasnik baze).
N-1  nacrt do 256 KB i dubine 10; zapis registra do 64 KB.
N-2  pogrešan tip vrijednosti u registru vraća VALIDACIJA s nazivom polja, a ne sirovu grešku baze.
Samo sintetički podaci, lokalna baza. Pokretanje: python tests/50_zastita.py
"""
import os, sys, uuid
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lib import T, reset, korisnik, rpc, sql, J, potpun_sadrzaj

t = T()
reset()
LI = korisnik('lider@primjer.invalid', 'Lider Test', 'lider')
DI = korisnik('direktor@primjer.invalid', 'Direktor Test', 'direktor')
G, M = 2027, 1


def r_(sub, fn, **kw):
    r, e = rpc(sub, fn, **kw)
    if r is None:
        print('SQL-GREŠKA', fn, (e or '')[:300])
    return r or {}


def odbijeno(izraz, naziv, poruka='nepromjenjiv'):
    out = sql(f'begin; {izraz}; rollback;')
    t.check(out.startswith('ERR:') and poruka in out, naziv, out[:200])


# ---------- tok s potpunim izvještajem: sve dozvoljene promjene i dalje rade ----------
n = r_(LI, 'idss_pv_spremi_nacrt', p_godina=G, p_mjesec=M, p_sadrzaj=J(potpun_sadrzaj()), p_revizija=None, p_zahtjev=None)
p = r_(LI, 'idss_pv_podnesi', p_godina=G, p_mjesec=M, p_revizija=n.get('revizija'), p_zahtjev=None)
t.check(p.get('ok'), 'lider podnosi izvještaj', p)
v = r_(DI, 'idss_pv_vrati', p_godina=G, p_mjesec=M, p_napomena='Molim dopunu cjeline B.')
t.check(v.get('ok'), 'direktor vraća izvještaj (podnesen → vraćen dozvoljeno)', v)
iz = r_(LI, 'idss_pv_izvjestaj', p_godina=G, p_mjesec=M)
rev = (iz.get('izvjestaj') or iz.get('podaci', {}).get('izvjestaj') or {}).get('revizija') or sql(f'select revizija from lider.izvjestaji where godina={G} and mjesec={M}')
s2 = potpun_sadrzaj(); s2['B']['postignuca'] += ' Dopuna nakon vraćanja.'
n = r_(LI, 'idss_pv_spremi_nacrt', p_godina=G, p_mjesec=M, p_sadrzaj=J(s2), p_revizija=int(rev), p_zahtjev=None)
t.check(n.get('ok'), 'lider dopunjuje vraćen izvještaj', n)
p = r_(LI, 'idss_pv_podnesi', p_godina=G, p_mjesec=M, p_revizija=n.get('revizija'), p_zahtjev=None)
t.check(p.get('ok') and p.get('ciklus') == 2, 'ponovno podnošenje (ciklus 2)', p)

# podnesen: sadržaj se ne mijenja ni direktnim SQL-om, status se smije mijenjati kroz funkcije
odbijeno(f"update lider.izvjestaji set sadrzaj = '{{}}'::jsonb where godina={G} and mjesec={M}",
         'podnesen izvještaj: sadržaj se ne mijenja direktnim SQL-om', 'Sadržaj podnesenog')
odbijeno(f'delete from lider.izvjestaji where godina={G} and mjesec={M}', 'podnesen izvještaj se ne briše', 'ne briše')

o = r_(DI, 'idss_pv_odobri', p_godina=G, p_mjesec=M, p_ocjena=8)
t.check(o.get('ok'), 'direktor odobrava (podnesen → odobren dozvoljeno)', o)
odbijeno(f"update lider.izvjestaji set status = 'nacrt' where godina={G} and mjesec={M}", 'odobren izvještaj se ne vraća u nacrt', 'samo zaključava')
odbijeno(f'update lider.izvjestaji set direktor_ocjena = 10 where godina={G} and mjesec={M}', 'ocjena odobrenog izvještaja se ne mijenja', 'samo zaključava')
z = r_(DI, 'idss_pv_zakljucaj', p_godina=G, p_mjesec=M)
t.check(z.get('ok'), 'direktor zaključava (odobren → zaključan dozvoljeno)', z)
odbijeno(f"update lider.izvjestaji set status = 'odobren' where godina={G} and mjesec={M}", 'zaključan izvještaj se ne otključava', 'Zaključan')
odbijeno(f'update lider.izvjestaji set azuriran = now() where godina={G} and mjesec={M}', 'zaključan izvještaj: nijedna kolona se ne mijenja', 'Zaključan')
odbijeno('truncate lider.izvjestaji cascade', 'TRUNCATE izvještaja odbijen')

# trag i snimci
t.check(int(sql('select count(*) from lider.izvjestaj_snimci')) == 2, 'dva snimka (dva podnošenja)')
odbijeno("update lider.izvjestaj_snimci set sadrzaj = '{}'::jsonb", 'snimak se ne mijenja')
odbijeno('delete from lider.izvjestaj_snimci', 'snimak se ne briše')
odbijeno('truncate lider.izvjestaj_snimci', 'TRUNCATE snimaka odbijen')
odbijeno("update lider.revizorski_trag set sazetak = '{}'::jsonb", 'revizorski trag se ne mijenja')
odbijeno('delete from lider.revizorski_trag', 'revizorski trag se ne briše')
odbijeno('truncate lider.revizorski_trag', 'TRUNCATE traga odbijen')
t.check(int(sql("select count(*) from lider.revizorski_trag where akcija in ('PODNESENO','VRACENO','ODOBRENO','ZAKLJUCANO')")) >= 5,
        'trag sadrži sve korake toka')

# nacrt koji nikad nije podnesen smije se obrisati (npr. administrativno čišćenje)
r_(LI, 'idss_pv_spremi_nacrt', p_godina=G, p_mjesec=2, p_sadrzaj=J({}), p_revizija=None, p_zahtjev=None)
out = sql(f'begin; delete from lider.izvjestaji where godina={G} and mjesec=2; rollback;')
t.check(not out.startswith('ERR:'), 'nepodnesen nacrt se smije obrisati', out[:200])

# ---------- N-1: veličina i dubina ----------
velik = {'B': {'postignuca': 'A' * 300000}}
t.check(r_(LI, 'idss_pv_spremi_nacrt', p_godina=G, p_mjesec=3, p_sadrzaj=J(velik), p_revizija=None, p_zahtjev=None).get('kod') == 'PREVELIK_UNOS',
        'nacrt veći od 256 KB odbijen')
duboko = {'B': {'x': [[[[[[[[[[['dno']]]]]]]]]]]}}
t.check(r_(LI, 'idss_pv_spremi_nacrt', p_godina=G, p_mjesec=3, p_sadrzaj=J(duboko), p_revizija=None, p_zahtjev=None).get('kod') == 'PARAMETAR',
        'previše ugniježđen nacrt odbijen')
t.check(r_(LI, 'idss_pv_spremi_nacrt', p_godina=G, p_mjesec=3, p_sadrzaj=J(potpun_sadrzaj()), p_revizija=None, p_zahtjev=None).get('ok'),
        'uobičajen nacrt i dalje prolazi')
t.check(r_(LI, 'idss_pv_registar_upis', p_tabela='aktivnosti',
           p_podatak=J({'godina': G, 'mjesec': M, 'naslov': 'Naslov', 'opis': 'B' * 70000})).get('kod') == 'PREVELIK_UNOS',
        'zapis registra veći od 64 KB odbijen')

# ---------- N-2: tipovi s porukom uz polje ----------
SLUCAJEVI = [
    ('mentorske_sesije', {'datum': '2027-02-30', 'trajanje_min': 45, 'tema': 'Tema'}, 'datum'),
    ('mentorske_sesije', {'datum': 'nije-datum', 'trajanje_min': 45, 'tema': 'Tema'}, 'datum'),
    ('mentorske_sesije', {'datum': '2027-01-10', 'trajanje_min': 'abc', 'tema': 'Tema'}, 'trajanje_min'),
    ('mentorske_sesije', {'datum': '2027-01-10', 'trajanje_min': '99999999999', 'tema': 'Tema'}, 'trajanje_min'),
    ('aktivnosti', {'godina': 'x', 'mjesec': 1, 'naslov': 'Naslov'}, 'godina'),
    ('aktivnosti', {'godina': G, 'mjesec': 1, 'naslov': 'Naslov', 'planirano': 'možda'}, 'planirano'),
    ('aktivnosti', {'godina': G, 'mjesec': 1, 'naslov': 'Naslov', 'id': 'nije-uuid'}, 'id'),
    ('rizici', {'opis': 'Opis rizika', 'rok': '0000-00-00'}, 'rok'),
    ('kpi_rezultati', {'kod': 'OPAZANJA', 'godina': G, 'mjesec': 1, 'stvarno': 'mnogo'}, 'stvarno'),
]
for tab, pod, polje in SLUCAJEVI:
    r = r_(LI, 'idss_pv_registar_upis', p_tabela=tab, p_podatak=J(pod))
    t.check(r.get('kod') == 'VALIDACIJA' and r.get('polje') == polje and polje in r.get('poruka', ''),
            f'{tab}: neispravno polje „{polje}“ → poruka uz polje', r)

# ograničenja tabele (dužina teksta, šifarnik, broj izvan raspona) → VALIDACIJA, ne sirova greška
r = r_(LI, 'idss_pv_registar_upis', p_tabela='radionice', p_podatak=J({'datum': '2027-01-10', 'tema': 'T'}))
t.check(r.get('kod') == 'VALIDACIJA' and 'tema' in r.get('poruka', ''), 'prekratka tema radionice → VALIDACIJA s nazivom polja', r)
r = r_(LI, 'idss_pv_registar_upis', p_tabela='kpi_rezultati', p_podatak=J({'kod': 'NEPOSTOJECI_KOD', 'godina': G, 'mjesec': 1, 'stvarno': 1}))
t.check(r.get('kod') == 'VALIDACIJA' and 'KPI' in r.get('poruka', ''), 'nepostojeći KPI kod → VALIDACIJA', r)
r = r_(LI, 'idss_pv_registar_upis', p_tabela='kpi_rezultati', p_podatak=J({'kod': 'OPAZANJA', 'ustanova': 'IDSS', 'godina': G, 'mjesec': 1, 'stvarno': '1e400'}))
t.check(r.get('kod') == 'VALIDACIJA', 'prevelik broj → VALIDACIJA', r)
r = r_(LI, 'idss_pv_registar_upis', p_tabela='mentorske_sesije', p_podatak=J({'datum': '2027-01-10', 'trajanje_min': 45, 'tema': 'Uobičajena tema'}))
t.check(r.get('ok'), 'ispravan zapis i dalje prolazi', r)

# nijedna od grešaka nije ostavila djelimičan upis ni trag
t.check(int(sql("select count(*) from lider.mentorske_sesije")) == 1, 'odbijeni upisi nisu ništa upisali')
t.check(int(sql("select count(*) from lider.revizorski_trag where akcija = 'UPIS'")) == 1, 'trag bilježi samo uspješan upis')

sys.exit(t.kraj('50_zastita'))
