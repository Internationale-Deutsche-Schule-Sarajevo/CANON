"""Preglednik (Playwright) nad lokalnom bazom — revizija 05.12.2026. (PV-01, PV-03, PV-04, PV-05, PV-08).

Lider predaje izvještaj kroz stranicu, direktor vraća / odobrava / zaključava, admin vidi samo
administraciju, KPI na početnoj (D1a), sesija pri prekidu mreže i isteku prijave.
Pokretanje: python tests/e2e/tok.py [putanja_do_index.html]   (postavke baze: vidi tests/lib.py)
"""
import os, pathlib, sys, tempfile, uuid
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
import okvir
from lib import T, rpc, sql, J, potpun_sadrzaj
from playwright.sync_api import sync_playwright

t = T()
KORIJEN = pathlib.Path(__file__).resolve().parents[2]
PAGE = (pathlib.Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else KORIJEN / 'index.html').as_uri()
OUT = os.path.join(tempfile.gettempdir(), 'idss_pv_e2e'); os.makedirs(OUT, exist_ok=True)
okvir.priprema()
LI = okvir.KORISNICI['lider@primjer.invalid']
ANON = 'Bearer eyJ'   # javni ključ počinje ovako; RPC se nikad ne smije slati s njim


def prijava(pg, em):
    pg.fill('#p-email', em); pg.fill('#p-loz', okvir.LOZINKA); pg.click('button.dugme.zlato')


def period(pg, g, m):
    pg.locator('main select[aria-label=Godina]').first.select_option(str(g)); pg.wait_for_timeout(400)
    pg.locator('main select[aria-label=Mjesec]').first.select_option(str(m)); pg.wait_for_timeout(600)


def nav(pg, tekst):
    pg.click(f'nav.nav a:text-is("{tekst}")'); pg.wait_for_timeout(500)


def poruke(pg):
    return ' | '.join(pg.locator('.poruka').all_inner_texts())


def svi_ekrani(pg, ko):
    """Svaki ekran iz navigacije se otvara bez greške (PV-09: početna se ranije rušila)."""
    for ime in pg.locator('nav.nav a').all_text_contents():
        pg.click(f'nav.nav a:text-is("{ime}")'); pg.wait_for_timeout(700)
        try: pg.wait_for_selector('main h1, main .poruka.greska', timeout=10000)
        except Exception: pass
        gr = pg.locator('main .poruka.greska').all_inner_texts()
        t.check(not gr and pg.locator('main h1').count() >= 1, f'{ko}: ekran „{ime}“ se prikazuje', gr[:1])


with sync_playwright() as p:
    br, ctx, pg, greske = okvir.pokreni(p)
    pg.goto(PAGE); pg.wait_for_selector('#p-email')
    t.check('demo' not in pg.inner_text('#aplikacija').lower(), 'prijava: bez demo režima')
    # ---------- prijava istog oblika kao Pedagog i Psiholog (05.12.2026.) ----------
    t.check(pg.title() == 'Prijava · IDSS Pedagoško vodstvo', 'prijava: naslov kartice', pg.title())
    t.check(pg.locator('main.prijava h1').text_content() == 'IDSS Pedagoško vodstvo'
            and pg.locator('main.prijava img[alt=IDSS]').count() == 1
            and pg.locator('main.prijava .podnaslov').text_content() == 'Mjesečni izvještaj pedagoškog vodstva za direktora škole',
            'prijava: logo, naslov i podnaslov kao Pedagog/Psiholog')
    t.check(pg.locator('.karton-lidera').count() == 0 and pg.locator('main.prijava form .polje').count() == 2
            and pg.locator('main.prijava > *').count() == 4,
            'prijava: logo, naslov, podnaslov i forma — bez dodatnih informacija')
    av = pg.evaluate("getComputedStyle(document.querySelector('main.prijava'), '::before').backgroundImage")
    t.check(av.count('url(') == 1 and 'image/webp' in av, 'prijava: avatar lidera (Amina), ne avatar iz aplikacije Pedagog', av[:60])
    pg.fill('#p-email', 'lider@primjer.invalid'); pg.fill('#p-loz', 'pogresna-lozinka'); pg.click('#p-dugme')
    pg.wait_for_selector('#p-poruka .greska-okvir'); pg.wait_for_timeout(6500)
    t.check('Neispravna e-pošta ili lozinka' in pg.locator('#p-poruka').text_content() and pg.locator('#p-dugme').is_enabled()
            and pg.locator('#p-dugme').text_content() == 'Prijavi se',
            'prijava: pogrešna lozinka — poruka ostaje vidljiva, dugme ponovo aktivno', pg.locator('#p-poruka').text_content())
    prijava(pg, 'lider@primjer.invalid'); pg.wait_for_selector('text=Ukupna realizacija')
    t.check(pg.title() == 'Početna · IDSS Pedagoško vodstvo', 'nakon prijave: naslov kartice', pg.title())
    pg.reload(); pg.wait_for_selector('text=Ukupna realizacija', timeout=15000)
    t.check(pg.locator('#p-email').count() == 0, 'osvježavanje stranice (F5) ne odjavljuje korisnika')
    t.check(pg.locator('nav.nav a').count() == 16, 'lider: 16 stavki navigacije', pg.locator('nav.nav a').count())
    svi_ekrani(pg, 'lider')

    # ---------- školski kalendar (008): sve tri ustanove, filter, uskoro ----------
    nav(pg, 'Školski kalendar'); pg.wait_for_selector('h1:has-text("Školski kalendar 2026/2027")')
    opcije = pg.locator('main select[aria-label=Ustanova] option').all_text_contents()
    t.check(opcije == ['Sve ustanove', 'IDSS osnovna škola', 'IDSS predškolska grupa', 'Vrtić IMH'], 'školski kalendar: sve tri ustanove u filteru', opcije)
    pg.locator('main select[aria-label=Ustanova]').select_option('IMH'); pg.wait_for_timeout(300)
    ust = set(pg.locator('main .sk-tabela tbody td:nth-child(2)').all_text_contents())
    t.check(ust == {'Vrtić IMH'}, 'školski kalendar: filter ustanove', ust)
    pg.locator('#sk-prosli').check(); pg.wait_for_timeout(300)
    t.check(pg.locator('main h2:text-is("septembar 2026.")').count() == 1, 'školski kalendar: prošli datumi na zahtjev')
    t.check(pg.locator('main .sk-oznaka.sk-neradni').count() > 0 and 'Dan državnosti BiH' in pg.inner_text('main'), 'školski kalendar: praznici označeni')
    nav(pg, 'Kalendar'); period(pg, 2026, 11)
    t.check(pg.locator('.kal-dan .stavka.skola:has-text("Dan državnosti BiH")').count() >= 1, 'mjesečni kalendar prikazuje školske datume')
    period(pg, 2026, 12)
    rok_celija = pg.locator('.kal-dan:has(.stavka.rok) .n').all_text_contents()
    t.check(rok_celija == ['7'], 'mjesečni kalendar: rok za novembarski izvještaj 7. 12. (5. 12. je subota)', rok_celija)
    period(pg, 2027, 3)
    rok_celija = pg.locator('.kal-dan:has(.stavka.rok) .n').all_text_contents()
    t.check(rok_celija == ['5'], 'mjesečni kalendar: rok za februar 5. 3. 2027.', rok_celija)

    # ---------- lider: izvještaj za januar 2027. ----------
    nav(pg, 'Mjesečni izvještaj'); pg.wait_for_selector('#sec-B-postignuca'); period(pg, 2027, 1)
    pg.wait_for_selector('h1:has-text("januar 2027")')
    pg.click('button:text-is("Validiraj i podnesi")'); pg.wait_for_timeout(1200)
    tx = poruke(pg)
    t.check('B: Najvažnija realizovana postignuća' in tx and 'E: Harmonizacija' in tx and 'N: Opća procjena' in tx,
            'prazan izvještaj: preglednik navodi obavezna polja', tx[:300])
    t.check(sql("select count(*) from lider.izvjestaji where status = 'podnesen'") == '0', 'prazan izvještaj nije podnesen')
    s = potpun_sadrzaj()
    pg.fill('#sec-B-postignuca', s['B']['postignuca']); pg.fill('#sec-B-prioriteti', s['B']['prioriteti'])
    pg.fill('#sec-N-opca_procjena', s['N']['opca_procjena']); pg.fill('#sec-N-fokus_narednog', s['N']['fokus_narednog'])
    pg.click('button:text-is("Dodaj analitički red")'); pg.fill('textarea[aria-label="Činjenica"]', 'Sintetička činjenica iz preglednika')
    pg.wait_for_timeout(1500)   # automatsko čuvanje nacrta
    pg.click('button:text-is("Validiraj i podnesi")'); pg.wait_for_timeout(2000)
    t.check('Izvještaj je podnesen' in poruke(pg), 'lider podnosi izvještaj kroz stranicu (ranije nemoguće)', poruke(pg)[:300])
    t.check(sql("select status||'/'||ciklus||'/'||na_vrijeme from lider.izvjestaji where godina = 2027 and mjesec = 1") == 'podnesen/1/true', 'baza: podnesen, ciklus 1, na vrijeme')
    t.check(sql("select sadrzaj->'E'->0->>'c_injenica' from lider.izvjestaj_snimci") == 'Sintetička činjenica iz preglednika', 'snimak čuva sadržaj iz preglednika')
    t.check(pg.locator('button:text-is("Sačuvaj nacrt")').count() == 0 and pg.locator('#sec-B-postignuca[disabled]').count() == 1, 'podnesen izvještaj: polja zaključana')
    okvir.slika(pg, OUT + '/01_lider_podneseno.png', full_page=True)

    # ---------- KPI na početnoj (D1a) ----------
    for kod, ust, st, zn in [('OPAZANJA', 'IDSS', 2, 'OK'), ('IZVJESTAJ_NA_VRIJEME', 'ZAJEDNICKO', 1, 'OK'), ('KONSULTACIJE', 'IMH', None, 'N/A')]:
        rpc(LI, 'idss_pv_registar_upis', p_tabela='kpi_rezultati', p_podatak=J({'kod': kod, 'ustanova': ust, 'godina': 2027, 'mjesec': 1, 'stvarno': st, 'znak': zn}))
    nav(pg, 'Početna'); pg.wait_for_selector('text=Ukupna realizacija')
    t.check(pg.inner_text('.kpi-kartica .v >> nth=0').strip() == '75 %', 'početna: ukupni KPI 75 % (ranije 101 %)', pg.inner_text('.kpi-kartica .v >> nth=0'))
    t.check('Žuto' in pg.locator('.kpi-kartica >> nth=0').text_content(), 'status 75 % je žuto')
    ucinak = pg.locator('td.ucinak').all_inner_texts()
    t.check('50 %' in ucinak and '100 %' in ucinak and '—' in ucinak, 'stavke: 50 %, 100 %, N/A bez procenta', ucinak)
    okvir.slika(pg, OUT + '/02_pocetna_kpi.png', full_page=True)
    pg.click('button:text-is("Odjava")'); pg.wait_for_selector('#p-email')
    t.check(pg.evaluate("sessionStorage.getItem('pv_sesija')") is None, 'odjava briše sesiju')

    # ---------- direktor: vraćanje, odobrenje, zaključavanje ----------
    prijava(pg, 'direktor@primjer.invalid'); pg.wait_for_selector('text=Ukupna realizacija')
    nav(pg, 'Mjesečni izvještaj'); pg.wait_for_selector('h1:has-text("Mjesečni izvještaj")')
    t.check(pg.locator('h1:has-text("januar 2027")').count() == 1, 'direktor: isti period ostaje odabran')
    t.check(pg.locator('button:text-is("Sačuvaj nacrt")').count() == 0, 'direktor: podnesen izvještaj se ne uređuje (čeka odluku)')
    pg.fill('#dir-napomena', 'Dopunite cjelinu E rokovima.'); pg.click('button:text-is("Vrati na doradu")'); pg.wait_for_timeout(1500)
    t.check(sql("select status from lider.izvjestaji where godina = 2027 and mjesec = 1") == 'vracen', 'direktor vraća na doradu kroz stranicu')
    iz = rpc(LI, 'idss_pv_izvjestaj', p_godina=2027, p_mjesec=1)[0]['izvjestaj']
    n = rpc(LI, 'idss_pv_spremi_nacrt', p_godina=2027, p_mjesec=1, p_sadrzaj=J(iz['sadrzaj']), p_revizija=iz['revizija'], p_zahtjev=str(uuid.uuid4()))[0]
    t.check(rpc(LI, 'idss_pv_podnesi', p_godina=2027, p_mjesec=1, p_revizija=n['revizija'], p_zahtjev=None)[0].get('ok'), 'lider ponovo podnosi')
    nav(pg, 'Početna'); nav(pg, 'Mjesečni izvještaj'); pg.wait_for_selector('#dir-ocjena')
    pg.fill('#dir-ocjena', '8'); pg.click('button:text-is("Odobri")'); pg.wait_for_timeout(1500)
    t.check(sql("select status||'/'||direktor_ocjena from lider.izvjestaji where godina = 2027 and mjesec = 1") == 'odobren/8', 'direktor odobrava (ocjena 8)')
    pg.click('button:text-is("Zaključaj period")'); pg.wait_for_timeout(1500)
    t.check(sql("select status from lider.izvjestaji where godina = 2027 and mjesec = 1") == 'zakljucan', 'direktor zaključava period')
    okvir.slika(pg, OUT + '/03_direktor_zakljucano.png', full_page=True)
    t.check(pg.locator('nav.nav a').count() == 16, 'direktor: svih 16 stavki navigacije (sva prava, 006)', pg.locator('nav.nav a').count())
    nav(pg, 'Mentorstvo'); t.check(pg.locator('button:text-is("Dodaj zapis")').count() == 1, 'direktor: može dodavati zapise u registre')
    svi_ekrani(pg, 'direktor')
    pg.click('button:text-is("Odjava")'); pg.wait_for_selector('#p-email')

    # ---------- admin (D2): samo administracija ----------
    prijava(pg, 'admin@primjer.invalid'); pg.wait_for_selector('h1:text-is("Administracija")')
    stavke = pg.locator('nav.nav a').all_text_contents()
    t.check(stavke == ['Administracija'], 'admin: navigacija samo „Administracija“', stavke)
    t.check(not [z for z in okvir.ZAHTJEVI if z[1].endswith(okvir.KORISNICI['admin@primjer.invalid']) and z[0] not in ('idss_pv_profil',)],
            'admin: stranica ne traži izvještaje ni registre')
    pg.click('button:text-is("Odjava")'); pg.wait_for_selector('#p-email')

    # ---------- sesija (PV-04) ----------
    okvir.TRAJANJE['lider@primjer.invalid'] = 20   # svaki poziv traži osvježavanje prijave (< 30 s)
    prijava(pg, 'lider@primjer.invalid'); pg.wait_for_selector('text=Ukupna realizacija')
    ctx.route(okvir.URL + '/auth/v1/token?grant_type=refresh_token', lambda r: r.abort())
    nav(pg, 'Rizici'); pg.wait_for_timeout(800)
    t.check('Nema veze' in pg.inner_text('main') and pg.evaluate("!!sessionStorage.getItem('pv_sesija')") and pg.locator('#p-email').count() == 0,
            'prekid mreže pri osvježavanju: poruka o mreži, korisnik ostaje prijavljen', pg.inner_text('main')[:200])
    ctx.unroute(okvir.URL + '/auth/v1/token?grant_type=refresh_token')
    nav(pg, 'Rizici'); pg.wait_for_timeout(800)
    t.check(pg.locator('.poruka.greska').count() == 0 and pg.locator('h1').count() >= 1, 'nakon povratka mreže rad se nastavlja bez nove prijave', pg.inner_text('main')[:200])
    okvir.TRAJANJE.pop('lider@primjer.invalid')
    # istekla prijava (server odbija osvježavanje): povratak na prijavu s porukom
    pg.click('button:text-is("Odjava")'); pg.wait_for_selector('#p-email')
    prijava(pg, 'lider@primjer.invalid'); pg.wait_for_selector('text=Ukupna realizacija')
    ctx.route(okvir.URL + '/auth/v1/token?grant_type=refresh_token', lambda r: r.fulfill(status=400, headers={'access-control-allow-origin': '*'}, content_type='application/json', body='{"error":"invalid_grant"}'))
    n401 = {'n': 0}
    def jwt_istekao(route):
        n401['n'] += 1
        return route.fulfill(status=401, headers={'access-control-allow-origin': '*'}, content_type='application/json', body='{"code":"PGRST301","message":"JWT expired"}')
    ctx.route(okvir.URL + '/rest/v1/rpc/idss_pv_registar', jwt_istekao)
    nav(pg, 'Preporuke i mjere'); pg.wait_for_selector('#p-email', timeout=5000)
    t.check('Sesija je istekla' in pg.inner_text('#aplikacija') and pg.evaluate("sessionStorage.getItem('pv_sesija')") is None and n401['n'] == 1,
            'istekla prijava: jedan pokušaj osvježavanja, zatim prijava s porukom', n401)
    t.check(not [z for z in okvir.ZAHTJEVI if z[1].startswith(ANON)], 'nijedan RPC poziv nije poslan s javnim ključem', [z for z in okvir.ZAHTJEVI if z[1].startswith(ANON)][:3])

    # ---------- mobilni prikaz ----------
    ctx.unroute(okvir.URL + '/auth/v1/token?grant_type=refresh_token'); ctx.unroute(okvir.URL + '/rest/v1/rpc/idss_pv_registar')
    pg.set_viewport_size({'width': 390, 'height': 800})
    prijava(pg, 'lider@primjer.invalid'); pg.wait_for_selector('text=Ukupna realizacija'); pg.wait_for_timeout(500)
    # Napomena: zaglavlje je na uskom ekranu i prije revizije bilo šire od ekrana (vizuelni dizajn, van obima ove revizije).
    t.check(pg.locator('text=Ukupna realizacija').count() == 1, 'mobilni: početna se prikazuje')
    okvir.slika(pg, OUT + '/04_mobilni.png', full_page=True)
    t.check(not [g for g in greske if '401' not in g and '400' not in g and 'ERR_FAILED' not in g], 'nema grešaka u konzoli', greske[:3])
    br.close()

sys.exit(1 if t.kraj('e2e tok') else 0)
