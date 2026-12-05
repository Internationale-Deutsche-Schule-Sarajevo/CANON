"""Probno okruženje za preglednik: stvarna lokalna baza (idss_test) iza presretnutih Supabase zahtjeva, bez mreže.
Revizija 05.12.2026. (N-6, N-10): zamjenjuje stari probni (demo) režim i Linux-putanje; radi na Linuxu, macOS-u i Windowsu.
Veza: PSQL=<putanja do psql>, PGHOST, PGPORT, PGUSER, PGPASSWORD (kao tests/reset.sh). Samo sintetički podaci."""
import json, os, re, subprocess, uuid

OVDJE = os.path.dirname(os.path.abspath(__file__))
TESTS = os.path.dirname(OVDJE)
URL = 'https://mundbastjijqnhpvdtzj.supabase.co'   # adresa ugrađena u index.html; svi zahtjevi prema njoj se presreću
PSQL = os.environ.get('PSQL', 'psql')
ENV = dict(os.environ, PGCLIENTENCODING='UTF8', PGOPTIONS='-c client_min_messages=warning')
DB = 'idss_test'
LOZINKA = 'Sinteticka-lozinka-1'
DANAS = '2026-11-02'          # serverski „danas“ u testu: tekući period za izvještaj je oktobar 2026.
KORISNICI = {}


def psql(s):
    r = subprocess.run([PSQL, '-X', '-At', '-q', '-d', DB, '-v', 'ON_ERROR_STOP=1', '-f', '-'], input=s,
                       capture_output=True, text=True, encoding='utf-8', env=ENV)
    return r.returncode, r.stdout.strip(), r.stderr.strip()


def lit(v):
    if v is None:
        return 'null'
    if isinstance(v, bool):
        return 'true' if v else 'false'
    if isinstance(v, (int, float)):
        return repr(v)
    if isinstance(v, (dict, list)):
        return "'" + json.dumps(v, ensure_ascii=False).replace("'", "''") + "'::jsonb"
    return "'" + str(v).replace("'", "''") + "'"


def rpc(sub, fn, args):
    pre = "set role authenticated;\ndo $x$ begin perform set_config('request.jwt.claim.sub', %s, false); perform set_config('idss.danas', %s, false); end $x$;\n" % (lit(sub or ''), lit(DANAS))
    rc, out, err = psql(pre + f"select public.{fn}({', '.join(f'{k} => {lit(v)}' for k, v in args.items())});")
    if rc != 0:
        return None, err
    return json.loads(out.splitlines()[-1]), None


def priprema():
    """Svježa baza (tests/reset.sh), testni sat i dva sintetička korisnika."""
    subprocess.run(['bash', os.path.join(TESTS, 'reset.sh')], check=True, env=ENV, stdout=subprocess.DEVNULL)
    sql = ["""create or replace function interno.danas() returns date language sql stable set search_path = '' as $$
  select coalesce(nullif(current_setting('idss.danas', true), '')::date, (now() at time zone 'Europe/Sarajevo')::date) $$;""",
           f"select set_config('idss.danas', '{DANAS}', false);"]
    for em, ime, uloga in [('pedagog@primjer.invalid', 'Test Pedagog', 'pedagog'), ('direktor@primjer.invalid', 'Test Direktor', 'direktor')]:
        u = str(uuid.uuid4()); KORISNICI[em] = u
        sql.append(f"insert into auth.users(id, email) values ('{u}', '{em}'); select interno.dodaj_profil('{em}', '{ime}', '{uloga}', date '2026-10-01');")
    rc, out, err = psql('\n'.join(sql))
    if rc != 0:
        raise SystemExit('Priprema baze nije uspjela: ' + err)


def rukuj(route):
    req = route.request
    h = {'access-control-allow-origin': '*', 'access-control-allow-headers': '*', 'access-control-allow-methods': '*'}
    if req.method == 'OPTIONS':
        return route.fulfill(status=204, headers=h)
    p = req.url[len(URL):]
    if p.startswith('/auth/v1/token'):
        b = json.loads(req.post_data or '{}')
        if 'refresh_token' in b:
            u = b['refresh_token'].split('.', 1)[1]
        else:
            u = KORISNICI.get(b.get('email'))
            if not u or b.get('password') != LOZINKA:
                return route.fulfill(status=400, headers=h, content_type='application/json',
                                     body=json.dumps({'error_code': 'invalid_credentials', 'msg': 'Invalid login credentials'}))
        em = [k for k, v in KORISNICI.items() if v == u][0]
        return route.fulfill(status=200, headers=h, content_type='application/json',
                             body=json.dumps({'access_token': 'a.' + u, 'refresh_token': 'r.' + u, 'expires_in': 3600, 'user': {'email': em}}))
    if p.startswith('/auth/v1/logout'):
        return route.fulfill(status=204, headers=h)
    m = re.match(r'/rest/v1/rpc/(idss_\w+)$', p)
    if m:
        auth = req.headers.get('authorization', '')
        sub = auth.split('a.', 1)[1] if auth.startswith('Bearer a.') else None
        r, e = rpc(sub, m.group(1), json.loads(req.post_data or '{}'))
        if r is None:
            return route.fulfill(status=400, headers=h, content_type='application/json', body=json.dumps({'message': e}))
        return route.fulfill(status=200, headers=h, content_type='application/json', body=json.dumps(r))
    return route.fulfill(status=404, headers=h, body='{}')


def pokreni(p, vp=None):
    br = p.chromium.launch(args=['--use-gl=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist', '--enable-webgl'])
    ctx = br.new_context(viewport=vp or {'width': 1440, 'height': 900}, locale='bs-BA', timezone_id='Europe/Sarajevo')
    ctx.route(URL + '/**', rukuj)
    ctx.route('https://idss.edu.ba/**', lambda r: r.fulfill(status=200, content_type='image/svg+xml', body='<svg xmlns="http://www.w3.org/2000/svg"/>'))
    pg = ctx.new_page()
    greske = []
    pg.on('pageerror', lambda e: greske.append('PAGEERROR ' + str(e)))
    pg.on('console', lambda m: greske.append('CONSOLE ' + m.text) if m.type == 'error' else None)
    return br, ctx, pg, greske


class T:
    def __init__(self):
        self.ok, self.bad = 0, []

    def check(self, uslov, naziv, detalj=''):
        if uslov:
            self.ok += 1
        else:
            self.bad.append(naziv); print('FAIL', naziv, str(detalj)[:300])

    def kraj(self, ime):
        print(f'{ime}: {self.ok} PASS, {len(self.bad)} FAIL')
        return 1 if self.bad else 0
