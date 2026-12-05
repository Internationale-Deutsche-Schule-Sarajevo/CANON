"""Sastavlja ALL_001-005.sql (cijela šema za novu bazu, redom 001 → 005) iz pojedinačnih migracija.
Pokretanje: python supabase/sastavi.py   (poslije svake izmjene neke od migracija)"""
import os

OVDJE = os.path.dirname(os.path.abspath(__file__))
DIJELOVI = ['001_osnova.sql', '002_validacija_bodovi.sql', '003_rpc.sql', '004_sigurnost.sql', '005_kalendar.sql']
sadrzaj = b''.join(open(os.path.join(OVDJE, f), 'rb').read() for f in DIJELOVI)
open(os.path.join(OVDJE, 'ALL_001-005.sql'), 'wb').write(sadrzaj)
print('OK ALL_001-005.sql', len(sadrzaj), 'bajtova')
