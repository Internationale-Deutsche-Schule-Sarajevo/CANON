"""Preglednik (Playwright) nad lokalnom bazom — revizija 05.12.2026. (N-6, N-10; zamjenjuje stare demo-skripte).
Pedagog popunjava i podnosi izvještaj za oktobar 2026., direktor odlučuje o preporuci i odobrava; školski kalendar;
XSS u tekstu, zlonamjerne rute, više veličina ekrana, bez grešaka u konzoli i bez probnog režima.
Pokretanje: python tests/e2e/tok.py [putanja_do_index.html]   (postavke baze: vidi okvir.py)
"""
import json, os, pathlib, sys, tempfile
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import okvir
from playwright.sync_api import sync_playwright

t = okvir.T()
KORIJEN = pathlib.Path(__file__).resolve().parents[2]
PAGE = (pathlib.Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else KORIJEN / 'index.html').as_uri()
OUT = os.path.join(tempfile.gettempdir(), 'idss_pedagog_e2e'); os.makedirs(OUT, exist_ok=True)
FX = json.loads((KORIJEN / 'tests' / 'fixtures' / 'potpun.json').read_text(encoding='utf-8').replace('2026-09-', '2026-10-'))
XSS = '<img src=x onerror="window.__x=1"><script>window.__x=1</script>'
okvir.priprema()


def fid(p): return 'f-' + ''.join(c if c.isalnum() else '-' for c in p)


def prijava(pg, em, lz=okvir.LOZINKA):
    pg.fill('#p-email', em); pg.fill('#p-loz', lz); pg.click('#p-dugme')


def slika(pg, ime, **k):
    try: pg.screenshot(path=os.path.join(OUT, ime), **k)
    except Exception: pass


with sync_playwright() as p:
    br, ctx, pg, greske = okvir.pokreni(p)
    pg.goto(PAGE); pg.wait_for_selector('#p-email')
    tekst = pg.inner_text('#aplikacija')
    t.check('Probni režim' not in tekst and pg.locator('#demo-ped, #demo-dir, #cfg-url, #cfg-kljuc').count() == 0,
            'prijava: bez probnog režima i bez ručne postavke veze (N-6)')
    t.check(pg.title() == 'Prijava · IDSS Pedagog', 'prijava: naslov kartice', pg.title())
    prijava(pg, 'pedagog@primjer.invalid', 'pogresna'); pg.wait_for_selector('#p-poruka .greska-okvir')
    t.check(pg.locator('#p-poruka .greska-okvir').count() == 1, 'pogrešna lozinka: poruka o grešci')
    prijava(pg, 'pedagog@primjer.invalid'); pg.wait_for_selector('.hero', timeout=15000)
    t.check('Test Pedagog' in pg.inner_text('header.traka'), 'zaglavlje: ime pedagoga')
    nav = pg.locator('nav.nav a').all_text_contents()
    t.check(nav == ['Moj izvještaj', 'Arhiva', 'Školski kalendar', 'Kako se boduje'], 'navigacija pedagoga', nav)
    slika(pg, '01_pocetna.png')

    # ---------- školski kalendar (005): IDSS i predškolska grupa, bez vrtića IMH ----------
    pg.click('nav.nav a:text-is("Školski kalendar")'); pg.wait_for_selector('h1:has-text("Školski kalendar 2026/2027")')
    opcije = pg.locator('main select[aria-label=Ustanova] option').all_text_contents()
    t.check(opcije == ['Sve ustanove', 'IDSS osnovna škola', 'IDSS predškolska grupa'], 'školski kalendar: IDSS i predškolska grupa, bez IMH', opcije)
    uskoro = pg.inner_text('main section.sk-panel')
    t.check('Dan državnosti BiH' in uskoro and 'Prvi dan škole' not in uskoro, 'školski kalendar: „Uskoro“ samo predstojeći datumi', uskoro[:200])
    pg.locator('#sk-prosli').check(); pg.wait_for_timeout(200)
    t.check('Prvi dan škole' in pg.inner_text('main'), 'školski kalendar: prošli datumi na zahtjev')
    t.check(pg.title() == 'Školski kalendar · IDSS Pedagog', 'školski kalendar: naslov kartice', pg.title())
    slika(pg, '02_skolski_kalendar.png', full_page=True)

    # ---------- pedagog: izvještaj za oktobar 2026. ----------
    pg.click('nav.nav a:text-is("Moj izvještaj")'); pg.wait_for_selector('.hero')
    pg.click('text=Započni izvještaj'); pg.wait_for_selector('.uredjivac', timeout=15000)

    def korak(k): pg.click('#kor-' + k); pg.wait_for_timeout(120)

    def unesi(prefix, o):
        for k, v in o.items():
            i = '#' + fid(prefix + '.' + k)
            if isinstance(v, list) and k == 'teme':
                for x in v: pg.locator(f'label:has-text("{x}") input').first.check()
            elif isinstance(v, (int, float)): pg.fill(i, str(v))
            elif k in ('ciljna_grupa', 'status', 'vrsta', 'ednevnik', 'utjecaj', 'ozbiljnost', 'kategorija'): pg.select_option(i, v)
            elif isinstance(v, str): pg.fill(i, v)
    for sek in ['ucenici', 'nastavnici', 'roditelji']:
        korak(sek); unesi(sek, FX[sek])
    korak('radionice')
    for n, st in enumerate(FX['radionice']['stavke']):
        pg.click('text=+ Dodaj radionicu'); pg.wait_for_timeout(60)
        for k in ['ciljna_grupa', 'status', 'qp05_zapis']: pg.select_option('#' + fid(f'radionice.stavke.{n}.{k}'), st[k])
        for k, v in st.items():
            if k not in ('ciljna_grupa', 'status', 'qp05_zapis'): pg.fill('#' + fid(f'radionice.stavke.{n}.{k}'), str(v))
    korak('usavrsavanje')
    for n, st in enumerate(FX['usavrsavanje']['stavke']):
        pg.click('text=+ Dodaj usavršavanje'); pg.wait_for_timeout(60)
        pg.select_option('#' + fid(f'usavrsavanje.stavke.{n}.vrsta'), st['vrsta'])
        for k, v in st.items():
            if k != 'vrsta': pg.fill('#' + fid(f'usavrsavanje.stavke.{n}.{k}'), str(v))
    korak('administracija'); unesi('administracija', FX['administracija'])
    korak('zakljucak'); unesi('zakljucak', FX['zakljucak'])
    # XSS: zlonamjeran tekst u polju se sprema i prikazuje samo kao tekst
    prvo = pg.locator('.uredjivac textarea').first
    stari = prvo.input_value(); prvo.fill(stari + ' ' + XSS); pg.wait_for_timeout(2600)
    korak('pregled'); pg.wait_for_timeout(400)
    t.check(pg.locator('#dug-podnesi').count() == 1 and not pg.is_disabled('#dug-podnesi'), 'pregled: potpun izvještaj se može podnijeti')
    slika(pg, '03_pregled.png', full_page=True)
    pg.click('#dug-podnesi'); pg.wait_for_selector('dialog[open]')
    pg.get_by_role('button', name='Podnesi', exact=True).click(); pg.wait_for_timeout(2500)
    if pg.locator('dialog[open]').count(): pg.click('dialog >> text=Nastavi')
    pg.wait_for_timeout(400)
    stanje = okvir.psql("select status from public.izvjestaji where godina = 2026 and mjesec = 10")[1]
    t.check(stanje == 'podnesen', 'izvještaj je podnesen u bazi', stanje)
    t.check(pg.evaluate('window.__x || null') is None and pg.locator('img[src="x"]').count() == 0, 'XSS: tekst iz polja se ne izvršava')

    # ---------- direktor: preporuka, odobrenje, arhiva ----------
    pg.get_by_role('button', name='Odjava').click(); pg.wait_for_selector('#p-email')
    prijava(pg, 'direktor@primjer.invalid'); pg.wait_for_selector('nav.nav a', timeout=15000); pg.wait_for_selector('main h1', timeout=15000)
    nav = pg.locator('nav.nav a').all_text_contents()
    t.check(nav == ['Pregled', 'Arhiva', 'Školski kalendar', 'Kako se boduje'], 'navigacija direktora', nav)
    pg.locator('tr:has-text("Oktobar") a:has-text("Pregledaj")').first.click(); pg.wait_for_selector('#dug-odobri', timeout=15000)
    t.check(pg.evaluate('window.__x || null') is None and pg.locator('img[src="x"]').count() == 0, 'XSS: direktor vidi tekst, ne izvršava ga')
    if pg.locator('#od-0').count():
        pg.select_option('#od-0', 'Odobreno'); pg.click('text=Spremi odluku'); pg.wait_for_timeout(800)
    pg.click('#dug-odobri'); pg.locator('.ocjena label').nth(4).click()
    pg.get_by_role('button', name='Odobri', exact=True).click(); pg.wait_for_timeout(1500)
    stanje = okvir.psql("select status from public.izvjestaji where godina = 2026 and mjesec = 10")[1]
    t.check(stanje == 'odobren', 'direktor je odobrio izvještaj', stanje)
    pg.evaluate("location.hash = '#/arhiva'"); pg.wait_for_selector('table')
    t.check('Oktobar 2026' in pg.inner_text('table'), 'arhiva: oktobar 2026.')
    pg.click('nav.nav a:text-is("Školski kalendar")'); pg.wait_for_selector('h1:has-text("Školski kalendar")')
    t.check(pg.locator('main .sk-tabela').count() > 0, 'direktor vidi školski kalendar')

    # ---------- zlonamjerne rute ne ruše aplikaciju ----------
    for h in ['#/izvjestaj/<img src=x onerror=alert(1)>', '#/novi/9999999/abc', '#/izvjestaj/../../etc', '#/__proto__/x']:
        pg.evaluate(f'location.hash = {json.dumps(h)}'); pg.wait_for_timeout(500)
    t.check(pg.evaluate('location.hash') in ('#/', '#/__proto__/x') and pg.locator('nav.nav').count() == 1, 'zlonamjerne rute: aplikacija ostaje ispravna', pg.evaluate('location.hash'))

    # ---------- veličine ekrana: bez vodoravnog skrola ----------
    for w, hgt in [(320, 640), (390, 844), (768, 1024), (1366, 768), (1920, 1080)]:
        pg.set_viewport_size({'width': w, 'height': hgt})
        for ruta in ['#/', '#/kalendar', '#/arhiva']:
            pg.evaluate(f'location.hash = {json.dumps(ruta)}'); pg.wait_for_timeout(500)
            sirina = pg.evaluate('document.documentElement.scrollWidth')
            t.check(sirina <= w + 1, f'{w}×{hgt} {ruta}: bez vodoravnog skrola', sirina)
    slika(pg, '04_mobilni_kalendar.png', full_page=True)
    t.check(not [g for g in greske if 'Failed to load resource' not in g], 'nema JS grešaka ni CSP prekršaja u konzoli', greske[:3])
    br.close()
sys.exit(t.kraj('e2e tok (Pedagog)'))
