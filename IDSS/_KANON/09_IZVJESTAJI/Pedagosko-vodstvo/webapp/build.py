#!/usr/bin/env python3
"""Sastavlja samostalan index.html iz src/ (+ CSP sa SHA-256 hashevima skripti).
Upotreba: build.py [--url URL --kljuc ANON_KLJUC --out PUTANJA]
Bez argumenata ugrađuje postavke produkcijskog projekta (javni anon ključ, kao Pedagog i Psiholog)
i piše index.html; isti krajevi redova (LF) na Windowsu i Linuxu (revizija 05.12.2026.)."""
import pathlib, hashlib, base64, json, argparse
r = pathlib.Path(__file__).parent; s = r / 'src'
URL = 'https://mundbastjijqnhpvdtzj.supabase.co'
KLJUC = ('eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Im11bmRiYXN0amlqcW5ocHZkdHpqIiwicm9sZSI6ImFub24i'
         'LCJpYXQiOjE3OTE5MTUwMjgsImV4cCI6MjEwNzQ5MTAyOH0.heAD1dBGnagNd98Np0HuiBE-FEWHXBiDeVZnfHmmOzE')
ap = argparse.ArgumentParser(); ap.add_argument('--url', default=URL); ap.add_argument('--kljuc', default=KLJUC); ap.add_argument('--out')
a = ap.parse_args()
js = '\n'.join((s / f).read_text(encoding='utf-8') for f in ['profil.js', 'logika.js', 'api.js', 'kalendar_skola.js', 'ui_osnova.js', 'ui_izvjestaj.js', 'ui_moduli.js'])
js = js.replace('</script', '<\\/script')
frame = "if(window.top!==window.self){document.documentElement.style.display='none';try{window.top.location=window.self.location}catch(e){}}"
cfg = ''
if a.url and a.kljuc:
    cfg = '<script>window.IDSS_CONFIG=' + json.dumps({'url': a.url, 'kljuc': a.kljuc}).replace('<', '\\u003c') + ';</script>\n'
def hs(t): return "'sha256-" + base64.b64encode(hashlib.sha256(t.encode('utf-8')).digest()).decode() + "'"
skripte = [frame, js, 'UI.pokreni();'] + ([cfg[len('<script>'):-len(';</script>\n') - 0] + ';'] if cfg else [])
connect = a.url.rstrip('/') if a.url else 'https://*.supabase.co'
csp = ("default-src 'none'; script-src " + ' '.join(hs(t) for t in skripte) + "; style-src 'unsafe-inline'; "
       "img-src https://idss.edu.ba data:; connect-src " + connect + "; base-uri 'none'; form-action 'none'; object-src 'none'")
out = (s / 'shell.html').read_text(encoding='utf-8')
out = out.replace('/*CSP*/', '<meta http-equiv="Content-Security-Policy" content="' + csp + '">').replace('/*FRAME*/', frame).replace('/*CFG*/', cfg)
out = out.replace('/*CSS*/', (s / 'stil.css').read_text(encoding='utf-8')).replace('/*JS*/', js)
dest = pathlib.Path(a.out) if a.out else r / 'index.html'
dest.parent.mkdir(parents=True, exist_ok=True)
with open(dest, 'w', encoding='utf-8', newline='\n') as h: h.write(out)   # LF i na Windowsu
print(dest, len(out.encode()), 'bajtova')
