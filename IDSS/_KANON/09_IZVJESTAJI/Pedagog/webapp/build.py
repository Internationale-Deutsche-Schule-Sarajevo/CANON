#!/usr/bin/env python3
"""Sastavlja samostalan index.html iz src/ (+ CSP sa SHA-256 hashevima skripti).
Upotreba:
  build.py --out PUTANJA                                   provjera/razvoj (bez produkcijske veze)
  build.py --url URL --kljuc ANON_KLJUC [--produkcija] [--ai-email E-POSTA]
                                                           RELEASE: piše index.html s ugrađenom vezom
Zaštita (lekcija iz DEC-27 Pedagoškog vodstva i G-04 revizije 04.12.2026.):
build bez --url/--kljuc NIKAD ne piše u index.html — tako se ne može tiho izgubiti produkcijska veza.
Svi dijelovi aplikacije moraju biti u src/; index.html se nikad ne uređuje ručno.
"""
import pathlib, hashlib, base64, json, argparse, sys
r = pathlib.Path(__file__).parent; s = r / 'src'
ap = argparse.ArgumentParser()
ap.add_argument('--url'); ap.add_argument('--kljuc'); ap.add_argument('--out')
ap.add_argument('--produkcija', action='store_true', help='oznaka produkcijskog builda (probni režim je uklonjen 05.12.2026., N-6)')
ap.add_argument('--ai-email', help='jedini račun kojem se prikazuje kartica AI ocjene')
a = ap.parse_args()
if bool(a.url) != bool(a.kljuc): sys.exit('GREŠKA: --url i --kljuc se zadaju zajedno.')
if not a.url and not a.out: sys.exit('GREŠKA: build bez --url/--kljuc mora imati --out (index.html se ne prepisuje bez produkcijske veze).')
MODULI = ['logika.js', 'api.js', 'kalendar_skola.js', 'scena3d.js', 'ui_osnova.js', 'ui_izvjestaj.js', 'ui_stampa.js', 'ui_ai.js']
js = '\n'.join((s / f).read_text(encoding='utf-8') for f in MODULI)
js = js.replace('</script', '<' + chr(92) + '/script')  # zatvaranje </script u JS-u
oci = (s / 'oci.js').read_text(encoding='utf-8')
frame = "if(window.top!==window.self){document.documentElement.style.display='none';try{window.top.location=window.self.location}catch(e){}}"
cfg_js = ''
if a.url:
    c = {'url': a.url, 'kljuc': a.kljuc}
    if a.produkcija: c['produkcija'] = True
    if a.ai_email: c['ai_email'] = a.ai_email
    cfg_js = 'window.IDSS_CONFIG=' + json.dumps(c).replace('<', '\u003c') + ';'
cfg = '<script>' + cfg_js + '</script>\n' if cfg_js else ''
def hs(t): return "'sha256-" + base64.b64encode(hashlib.sha256(t.encode('utf-8')).digest()).decode() + "'"
skripte = [frame] + ([cfg_js] if cfg_js else []) + [js, 'UI.pokreni();', oci]
connect = a.url.rstrip('/') if a.url else 'https://*.supabase.co'
csp = ("default-src 'none'; script-src " + ' '.join(hs(t) for t in skripte) + "; style-src 'unsafe-inline'; "
       "img-src https://idss.edu.ba data:; connect-src " + connect + "; base-uri 'none'; form-action 'none'; object-src 'none'")
out = (s / 'shell.html').read_text(encoding='utf-8')
for oznaka in ['/*CSP*/', '/*FRAME*/', '/*CFG*/', '/*CSS*/', '/*JS*/', '/*OCI*/']:
    assert out.count(oznaka) == 1, 'shell.html: oznaka ' + oznaka
out = out.replace('/*CSP*/', '<meta http-equiv="Content-Security-Policy" content="' + csp + '">').replace('/*FRAME*/', frame).replace('/*CFG*/', cfg)
out = out.replace('/*CSS*/', (s / 'stil.css').read_text(encoding='utf-8')).replace('/*OCI*/', oci).replace('/*JS*/', js)
dest = pathlib.Path(a.out) if a.out else r / 'index.html'
dest.write_text(out, encoding='utf-8', newline='\n'); print(dest, len(out.encode()), 'bajtova')
