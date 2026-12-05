"""Kopira zajednički ekran školskog kalendara u sve tri aplikacije, ili (s --provjeri) samo provjerava da su kopije iste.
  kalendar_skola.js  → <aplikacija>/webapp/src/kalendar_skola.js
  kalendar_skola.css → blok između oznaka „Školski kalendar“ na kraju stila aplikacije
Upotreba: python kalendar/provjeri_kopije.py [--provjeri]      (izlazni kod 1 ako se kopija razlikuje)"""
import os
import sys

OVDJE = os.path.dirname(os.path.abspath(__file__))
KORIJEN = os.path.dirname(OVDJE)
STIL = {'Pedagog': 'src/stil.css', 'Psiholog': 'src/stil_a.css', 'Pedagosko-vodstvo': 'src/stil.css'}
POCETAK, KRAJ = '/* ---------- Školski kalendar', '/* ---------- kraj: Školski kalendar ---------- */'


def citaj(p):
    with open(p, encoding='utf-8') as h:
        return h.read()


def pisi(p, t):
    with open(p, 'w', encoding='utf-8', newline='\n') as h:
        h.write(t)


def main(samo_provjera):
    js, css = citaj(os.path.join(OVDJE, 'kalendar_skola.js')), citaj(os.path.join(OVDJE, 'kalendar_skola.css')).strip() + '\n'
    razlike = 0
    for app, stil in STIL.items():
        cilj_js = os.path.join(KORIJEN, app, 'webapp', 'src', 'kalendar_skola.js')
        cilj_css = os.path.join(KORIJEN, app, 'webapp', stil)
        stari_js = citaj(cilj_js) if os.path.exists(cilj_js) else ''
        s = citaj(cilj_css)
        if POCETAK in s:
            i = s.index(POCETAK); j = s.index(KRAJ) + len(KRAJ) + 1
            novi_css = s[:i] + css + s[j:]
        else:
            novi_css = s.rstrip('\n') + '\n\n' + css
        for naziv, star, nov, put in (('JS', stari_js, js, cilj_js), ('CSS', s, novi_css, cilj_css)):
            if star != nov:
                razlike += 1
                print(('RAZLIKA ' if samo_provjera else 'AŽURIRANO ') + app + ' ' + naziv)
                if not samo_provjera:
                    pisi(put, nov)
    print('OK, kopije su iste' if not razlike else ('Kopije se razlikuju' if samo_provjera else 'Kopije ažurirane'))
    return 1 if (samo_provjera and razlike) else 0


if __name__ == '__main__':
    sys.exit(main('--provjeri' in sys.argv))
