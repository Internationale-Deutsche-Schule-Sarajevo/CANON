#!/usr/bin/env python3
"""Sastavlja zbirne SQL datoteke iz pojedinačnih (revizija 05.12.2026.):
  ALL_001-008.sql  — cijela šema za novu bazu (001 → 008), za SQL Editor ili testove;
  005_povrat.sql   — povrat migracije 005: ponovo primjenjuje definicije i prava iz 002–004.
Upotreba: python supabase/sastavi.py   (piše LF krajeve redova na svakom sistemu)."""
import os

D = os.path.dirname(os.path.abspath(__file__))


def citaj(f):
    return open(os.path.join(D, f), encoding='utf-8').read()


def pisi(f, tekst):
    with open(os.path.join(D, f), 'w', encoding='utf-8', newline='\n') as h:
        h.write(tekst)
    print('OK', f, len(tekst.encode('utf-8')), 'bajtova')


pisi('ALL_001-008.sql', '\n'.join(citaj(f) for f in
     ['001_osnova.sql', '002_rpc.sql', '003_sigurnost.sql', '004_public_rpc.sql', '005_sigurnost_kpi.sql', '006_direktor_sva_prava.sql', '007_zastita_i_provjera.sql', '008_kalendar.sql']))

ZAGLAVLJE = """-- =====================================================================
-- IDSS Pedagoško vodstvo — POVRAT migracije 005 (generisano: supabase/sastavi.py)
-- Vraća definicije funkcija i prava pristupa iz 002–004 (stanje prije 005).
-- Ne dira podatke. Pokreće se kao vlasnik baze, samo uz odobrenje direktora.
-- Napomena: pravo izvršavanja „za sve“ (PUBLIC) na funkcijama šeme lider se
-- namjerno ne vraća; aplikacija radi i bez njega (prava daje 003).
-- =====================================================================
begin;

alter function lider.radi_dan(date)                reset search_path;
alter function lider.rok_podnosenja(int, int)      reset search_path;
alter function lider.dodaj_radne_dane(date, int)   reset search_path;
alter function lider.trenutna_uloga()              set search_path = lider, public;

"""
pisi('005_povrat.sql', ZAGLAVLJE + '\n'.join(citaj(f) for f in ['002_rpc.sql', '003_sigurnost.sql', '004_public_rpc.sql'])
     + '\ncommit;\n')
