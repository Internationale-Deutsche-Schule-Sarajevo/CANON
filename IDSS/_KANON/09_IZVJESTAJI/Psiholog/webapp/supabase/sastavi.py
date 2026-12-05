#!/usr/bin/env python3
"""Sastavlja zbirne SQL datoteke aplikacije Psiholog iz dijelovi/*.sql (revizija 05.12.2026., paket A).
  PSIH_1_BAZA.sql        = svi dijelovi redom (01 … 07);
  PSIH_SVE_U_JEDNOM.sql  = PSIH_1_BAZA.sql + dio za profile (sve od zaglavlja „profili korisnika“ nadalje).
Upotreba: python supabase/sastavi.py   (piše LF krajeve redova)."""
import os

D = os.path.dirname(os.path.abspath(__file__))
OZNAKA = '-- =====================================================================\n-- IDSS Psiholog: profili korisnika'


def citaj(f):
    return open(os.path.join(D, f), encoding='utf-8').read()


def pisi(f, tekst):
    with open(os.path.join(D, f), 'w', encoding='utf-8', newline='\n') as h:
        h.write(tekst)
    print('OK', f, len(tekst.encode('utf-8')), 'bajtova')


baza = ''.join(citaj(os.path.join('dijelovi', f)) for f in sorted(os.listdir(os.path.join(D, 'dijelovi'))) if f.endswith('.sql'))
sve = citaj('PSIH_SVE_U_JEDNOM.sql')
i = sve.index(OZNAKA)
pisi('PSIH_1_BAZA.sql', baza)
pisi('PSIH_SVE_U_JEDNOM.sql', baza + sve[i:])
