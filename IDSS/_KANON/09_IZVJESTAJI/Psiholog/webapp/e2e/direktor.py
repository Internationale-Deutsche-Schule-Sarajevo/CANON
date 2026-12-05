import json, os, re, sys, uuid
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'tests'))
import okvir
from lib import T, sql, rpc, J
from uzorak import potpun, rizik, prep
from playwright.sync_api import sync_playwright
t = T(); R = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
import pathlib, tempfile
OUT = os.path.join(tempfile.gettempdir(), 'idss_psih_e2e'); os.makedirs(OUT, exist_ok=True)
okvir.priprema(); D = okvir.DANAS
PAGE = pathlib.Path(R, 'index.html').as_uri()
PS = okvir.KORISNICI['psiholog@idss.ba']
def r_(fn, **kw):
    r, e = rpc(PS, fn, D, **kw); assert r and r.get('ok'), (fn, r, e); return r
iz = r_('idss_psih_kreiraj', p_godina=2026, p_mjesec=9)['izvjestaj']
iz = r_('idss_psih_spremi', p_id=iz['id'], p_revizija=iz['revizija'], p_sadrzaj=J(potpun()), p_rizici=J([rizik()]), p_preporuke=J([prep()]))['izvjestaj']
iz = r_('idss_psih_podnesi', p_id=iz['id'], p_revizija=iz['revizija'])['izvjestaj']; ID = iz['id']

def prijava(pg, em):
    pg.fill('#p-email', em); pg.fill('#p-loz', 'Lozinka123!'); pg.click('#p-dugme')

with sync_playwright() as p:
    br, ctx, pg, greske = okvir.pokreni(p)
    pg.goto(PAGE); pg.wait_for_selector('#p-email'); prijava(pg, 'direktor@idss.ba'); pg.wait_for_selector('text=Čekaju Vašu odluku', timeout=10000) if False else pg.wait_for_selector('.kartica')
    # AI kartica (stub funkcije): samo direktor@idss.ba
    pg.click('text=Zatraži AI ocjenu'); pg.wait_for_selector('text=Test sažetak procjene', timeout=10000)
    t.check(pg.locator('text=Kako ide supervizija').count() == 1 and pg.locator('text=Pitanja za psihologa').count() == 1, 'AI kartica prikazuje odgovor (pitanja za psihologa)')
    okvir.slika(pg, OUT + '/07_ai.png', full_page=True)
    # PS-02 (revizija 05.12.2026.): posljednja AI ocjena se prikazuje i nakon osvježavanja stranice
    pg.reload(); pg.wait_for_selector('#ai-ocjena')
    t.check(pg.locator('text=Prikazana je posljednja AI ocjena').count() == 1 and pg.locator('text=Test sažetak procjene').count() == 1, 'AI ocjena ostaje vidljiva nakon osvježavanja')
    pg.goto(PAGE + '#/izvjestaj/' + ID); pg.wait_for_selector('#dug-vrati')
    # odobravanje blokirano dok preporuka čeka
    pg.click('#dug-odobri'); pg.click('input[name=ocj][value="4"]', force=True); pg.click('dialog button:has-text("Odobri")')
    pg.wait_for_selector('dialog[open] >> text=odluči', timeout=5000) if False else pg.wait_for_timeout(700)
    t.check('preporukama' in pg.inner_text('dialog[open]'), 'odobrenje blokirano dok preporuka nema odluku', pg.inner_text('dialog[open]')[-200:])
    pg.click('dialog button:has-text("Odustani")')
    # odluka: dorada traži komentar
    pg.select_option('#od-0', 'Potrebna dorada'); pg.click('text=Spremi odluku'); pg.wait_for_timeout(600)
    t.check(sql("select preporuke->0->>'odluka' from psih.izvjestaji") == 'Na čekanju', 'dorada bez komentara odbijena')
    pg.fill('#ok-0', 'Navedite okvirni trošak.'); pg.click('text=Spremi odluku'); pg.wait_for_timeout(900)
    t.check(sql("select preporuke->0->>'odluka' from psih.izvjestaji") == 'Potrebna dorada', 'dorada spremljena')
    pg.click('#dug-vrati'); pg.fill('#vr-nap', 'kratko'); pg.click('dialog button:has-text("Vrati na dopunu")'); pg.wait_for_timeout(300)
    t.check(sql("select status from psih.izvjestaji") == 'podnesen', 'prekratko obrazloženje odbijeno')
    pg.fill('#vr-nap', 'Dopunite preporuku i navedite trošak.'); pg.click('dialog button:has-text("Vrati na dopunu")'); pg.wait_for_timeout(1000)
    t.check(sql("select status from psih.izvjestaji") == 'vracen', 'vraćen na dopunu')
    pg.click('text=Odjava'); pg.wait_for_selector('#p-email')
    t.check(pg.evaluate("Object.keys(sessionStorage).filter(k => k.startsWith('idss_ai_')).length") == 0, 'odjava briše AI ocjenu iz preglednika')
    # psiholog dopunjuje
    prijava(pg, 'psiholog@idss.ba'); pg.wait_for_selector('.hero')
    okvir.slika(pg, OUT + '/08_vracen_pocetna.png', full_page=True)
    t.check(pg.locator('text=Vraćen').count() + pg.locator('text=dopun').count() > 0, 'psiholog vidi vraćeno')
    pg.goto(PAGE + '#/izvjestaj/' + ID); pg.wait_for_selector('#kor-ucenici', timeout=15000)
    t.check('Dopunite preporuku' in pg.inner_text('main'), 'psiholog vidi napomenu direktora')
    pg.click('#kor-preporuke'); pg.fill('#f-preporuke-0-obrazlozenje', 'Potreban stalni mirni prostor; trošak je nula jer se koristi postojeća prostorija.')
    pg.select_option('#f-preporuke-0-utjecaj', label='Nema troškova'); pg.wait_for_timeout(2300)
    pg.click('#kor-pregled'); pg.wait_for_selector('#dug-podnesi:not([disabled])'); pg.click('#dug-podnesi'); pg.click('dialog button:has-text("Podnesi")')
    pg.wait_for_selector('dialog[open] >> text=podnesen', timeout=15000); pg.click('dialog button:has-text("Nastavi")')
    t.check(sql("select status||ciklus from psih.izvjestaji") == 'podnesen2', 'ponovo podnesen (ciklus 2)')
    pg.click('text=Odjava'); pg.wait_for_selector('#p-email')
    prijava(pg, 'direktor@idss.ba'); pg.wait_for_selector('.kartica'); pg.goto(PAGE + '#/izvjestaj/' + ID); pg.wait_for_selector('#dug-odobri')
    pg.select_option('#od-0', 'Odobreno'); pg.click('text=Spremi odluku'); pg.wait_for_timeout(900)
    pg.click('#dug-odobri'); pg.click('input[name=ocj][value="4"]', force=True); pg.fill('#od-kom', 'Dobar izvještaj.'); pg.click('dialog button:has-text("Odobri")'); pg.wait_for_timeout(1200)
    t.check(sql("select status from psih.izvjestaji") == 'odobren', 'odobren')
    b = json.loads(sql("select bodovi from psih.izvjestaji"))
    t.check(b['konacno'] and b['direktor'] == 80 and b['ukupno'] == b['zbroj'] + 80 and b['max'] == 1000, 'konačni bodovi s ocjenom 4', (b['ukupno'], b['zbroj']))
    pg.goto(PAGE + '#/izvjestaj/' + ID); pg.wait_for_selector('.uspjeh'); okvir.slika(pg, OUT + '/09_odobren.png', full_page=True)
    pg.click('text=Odjava'); pg.wait_for_selector('#p-email'); prijava(pg, 'psiholog@idss.ba'); pg.wait_for_selector('.hero'); pg.wait_for_timeout(1500)
    t.check(pg.locator('dialog[open]').count() == 1, 'slavlje pri odobrenju')
    okvir.slika(pg, OUT + '/10_slavlje_odobreno.png')
    pg.keyboard.press('Escape'); pg.wait_for_timeout(300)
    pg.goto(PAGE + '#/bodovi'); pg.wait_for_selector('text=Kako se boduje'); tx = pg.inner_text('main')
    t.check('Opservacije u razredu' in tx and 'Povjerljivost i saglasnosti' in tx and 'QP 09' not in tx and 'eDnevnik' not in tx and 'Pedagog' not in tx, 'stranica bodovanja za psihologa')
    pg.goto(PAGE + '#/arhiva'); pg.wait_for_selector('table'); t.check('Septembar' in pg.inner_text('main'), 'arhiva')
    # školski kalendar (06_kalendar): IDSS i predškolska grupa, bez vrtića IMH
    pg.click('nav.nav a:text-is("Školski kalendar")'); pg.wait_for_selector('h1:has-text("Školski kalendar 2026/2027")')
    opcije = pg.locator('main select[aria-label=Ustanova] option').all_text_contents()
    t.check(opcije == ['Sve ustanove', 'IDSS osnovna škola', 'IDSS predškolska grupa'], 'školski kalendar: IDSS i predškolska grupa, bez IMH', opcije)
    t.check('Dan državnosti BiH' in pg.inner_text('main section.sk-panel'), 'školski kalendar: „Uskoro“ prikazuje Dan državnosti (25. 11.)')
    t.check(pg.locator('nav.nav a[aria-current=page]').text_content() == 'Školski kalendar', 'školski kalendar: oznaka u navigaciji')
    pg.locator('main select[aria-label="Vrsta datuma"]').select_option('NERADNI'); pg.wait_for_timeout(300)
    vrste = set(pg.locator('main .sk-tabela tbody .sk-oznaka').all_text_contents())
    t.check(vrste == {'Praznik (neradni dan)'}, 'školski kalendar: filter vrste', vrste)
    # mobilni prikaz
    pg.set_viewport_size({'width': 390, 'height': 800}); pg.goto(PAGE); pg.wait_for_selector('.hero'); pg.wait_for_timeout(800)
    t.check(pg.evaluate('document.documentElement.scrollWidth <= innerWidth + 1'), 'mobilni: bez vodoravnog skrola')
    okvir.slika(pg, OUT + '/11_mobilni.png', full_page=True)
    t.check(not [g for g in greske if 'ERR_TUNNEL' not in g and '400' not in g], 'nema grešaka u konzoli', greske[:3])
    br.close()
# PS-01 (revizija 05.12.2026.): AI poziv i sesija
with sync_playwright() as p:
    br, ctx, pg, greske = okvir.pokreni(p)
    pg.goto(PAGE); pg.wait_for_selector('#p-email'); prijava(pg, 'direktor@idss.ba'); pg.wait_for_selector('#ai-ocjena')
    # 1) prvi odgovor 401 (istekla prijava): jedno osvježavanje prijave, zatim uspjeh, sesija ostaje
    n = {'ai': 0}
    def ai_401(route):
        n['ai'] += 1
        if n['ai'] == 1:
            return route.fulfill(status=401, headers={'access-control-allow-origin': '*'}, content_type='application/json', body='{"msg":"Invalid JWT"}')
        return route.fallback()
    ctx.route(okvir.URL + '/functions/v1/psih-ai-ocjena', ai_401)
    pg.click('#dug-ai'); pg.wait_for_selector('text=Test sažetak procjene', timeout=15000)
    t.check(n['ai'] == 2 and pg.evaluate("!!sessionStorage.getItem('idss_psih_sesija')"), '401: jedno osvježavanje prijave, ocjena stiže, sesija ostaje', n)
    ctx.unroute(okvir.URL + '/functions/v1/psih-ai-ocjena', ai_401)
    # 2) prijava pred istekom + prekid mreže pri osvježavanju: poruka o mreži, sesija se NE briše
    #    Prijava ističe za 41 s: učitavanje stranice je ne osvježava (>30 s), a nakon 12 s AI poziv mora osvježiti, dok mreža „pada“.
    pg.evaluate("(() => { const s = JSON.parse(sessionStorage.getItem('idss_psih_sesija')); s.istice = Date.now() + 41000; sessionStorage.setItem('idss_psih_sesija', JSON.stringify(s)); })()")
    pg.reload(); pg.wait_for_selector('#ai-ocjena')
    ctx.route(okvir.URL + '/auth/v1/token**', lambda r: r.abort())
    pg.wait_for_timeout(12000)
    pg.click('#dug-ai'); pg.wait_for_selector('#ai-ocjena .greska-okvir', timeout=15000)
    t.check('Nema veze' in pg.inner_text('#ai-ocjena') and pg.evaluate("!!sessionStorage.getItem('idss_psih_sesija')"), 'prekid mreže pri osvježavanju: poruka o mreži, sesija ostaje', pg.inner_text('#ai-ocjena')[-160:])
    br.close()
sys.exit(1 if t.kraj('e2e direktor') else 0)
