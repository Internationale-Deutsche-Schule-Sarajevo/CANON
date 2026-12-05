"""Zajednički alati za testove Pedagoškog vodstva (obrazac aplikacije Psiholog, revizija 05.12.2026.).

Lokalni PostgreSQL, samo sintetički podaci. Postavke baze preko okruženja:
  PSQL=<putanja do psql>, PGHOST, PGPORT, PGUSER, PGPASSWORD (zadano: psql, localhost, 5432, postgres, 'pg').
"""
import json, os, subprocess, tempfile, uuid

ENV = dict(os.environ, PGPASSWORD=os.environ.get('PGPASSWORD', 'pg'), PGCLIENTENCODING='UTF8')
PSQL = os.environ.get('PSQL', 'psql')
VEZA = ['-h', os.environ.get('PGHOST', 'localhost'), '-p', os.environ.get('PGPORT', '5432'), '-U', os.environ.get('PGUSER', 'postgres')]
OVDJE = os.path.dirname(os.path.abspath(__file__))
KORIJEN = os.path.abspath(os.path.join(OVDJE, '..'))
TMP = os.path.join(tempfile.gettempdir(), 'idss_pv_testovi'); os.makedirs(TMP, exist_ok=True)
DB = os.environ.get('PV_TEST_DB', 'pv_test')
SHEMA = ['tests/00_okvir.sql', 'supabase/ALL_001-008.sql']


def psql(sql, db=None):
    r = subprocess.run([PSQL, '-X', '-At', '-q', *VEZA, '-d', db or DB, '-v', 'ON_ERROR_STOP=1', '-f', '-'],
                       input=sql, capture_output=True, text=True, encoding='utf-8', env=ENV)
    return r.returncode, r.stdout.strip(), r.stderr.strip()


def psql_datoteka(putanja, db=None):
    r = subprocess.run([PSQL, '-X', '-At', '-q', *VEZA, '-d', db or DB, '-v', 'ON_ERROR_STOP=1', '-f', putanja],
                       capture_output=True, text=True, encoding='utf-8', env=ENV)
    return r.returncode, r.stdout.strip(), r.stderr.strip()


class J:
    def __init__(self, v): self.v = v


def lit(v):
    if isinstance(v, (J, dict, list)):
        v = v.v if isinstance(v, J) else v
        return "'" + json.dumps(v, ensure_ascii=False).replace("'", "''") + "'::jsonb"
    if v is None:
        return 'null'
    if isinstance(v, bool):
        return 'true' if v else 'false'
    if isinstance(v, (int, float)):
        return repr(v)
    return "'" + str(v).replace("'", "''") + "'"


def poziv(sub, izraz, role='authenticated'):
    """Izvršava SQL izraz kao uloga `role` s identitetom `sub` (kao PostgREST). Vraća (izlaz|None, greska)."""
    pre = f"set role {role};"
    if sub:
        pre += f" do $$ begin perform set_config('request.jwt.claim.sub', '{sub}', false); end $$;"
    rc, out, err = psql(pre + f"\nselect {izraz};")
    if rc != 0:
        return None, err
    return out, None


def rpc(sub, fn, role='authenticated', shema='public', **kw):
    """Poziva <shema>.<fn> kao korisnik `sub`. Vraća (json|None, greska)."""
    args = ', '.join(f'{k} => {lit(v)}' for k, v in kw.items())
    out, err = poziv(sub, f'{shema}.{fn}({args})', role)
    if out is None:
        return None, err
    try:
        return json.loads(out.splitlines()[-1]), None
    except Exception:
        return None, out


def reset():
    """Nova prazna testna baza: okvir (auth, uloge) + cijela šema iz supabase/ALL_001-008.sql."""
    for k in ('drop database if exists ' + DB, 'create database ' + DB):
        subprocess.run([PSQL, '-X', '-q', *VEZA, '-d', 'postgres', '-c', k], capture_output=True, env=ENV, check=True)
    for f in SHEMA:
        rc, out, err = psql_datoteka(os.path.join(KORIJEN, f))
        if rc != 0:
            raise SystemExit(f'Učitavanje {f} nije uspjelo: {err[:500]}')


def sql(s):
    rc, out, err = psql(s)
    return out if rc == 0 else 'ERR:' + err


def korisnik(email, ime=None, uloga=None, pocetak='2027-01-04'):
    """Sintetički korisnik u auth.users; s ulogom dobija i profil (preko setup funkcije, kao vlasnik baze)."""
    u = str(uuid.uuid4())
    s = f"insert into auth.users(id,email) values ('{u}', {lit(email)});"
    if uloga:
        s += f" select lider.idss_pv_dodaj_profil({lit(email)}, {lit(ime or email)}, {lit(uloga)}, date '{pocetak}');"
    rc, out, err = psql(s)
    if rc != 0 or (uloga and '"ok": true' not in out):
        raise SystemExit(f'Korisnik {email}: {out} {err}')
    return u


class T:
    def __init__(self):
        self.ok = 0
        self.bad = []

    def check(self, cond, naziv, detalj=''):
        if cond:
            self.ok += 1
        else:
            self.bad.append(f'{naziv} {detalj}')
            print('FAIL', naziv, str(detalj)[:300])

    def kraj(self, ime):
        print(f'{ime}: {self.ok} PASS, {len(self.bad)} FAIL')
        return len(self.bad)


def potpun_sadrzaj():
    """Sintetički izvještaj sa svim obaveznim poljima (B, E, N)."""
    return {
        'B': {'postignuca': 'Sintetički test: uveden zajednički plan opažanja nastave.',
              'prioriteti': '1. Opažanja; 2. Mentorstvo; 3. Radionica za stručne radnike.'},
        'E': [{'c_injenica': 'Sintetička činjenica', 'znacenje': 'Značenje', 'potreba': 'Potreba', 'mjera': 'Mjera',
               'odgovornost': 'Lider', 'rok': '2027-02-01', 'provjera': 'Pregled'}],
        'N': {'opca_procjena': 'Sintetička opća procjena mjeseca.', 'fokus_narednog': 'Sintetički fokus narednog mjeseca.'},
    }
