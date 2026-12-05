-- =====================================================================
-- IDSS Psiholog — 07_zastita.sql (paket A, 05.12.2026., nalaz N-4 stres-testa)
-- Revizorski trag, snimci i izvještaji ne mogu se isprazniti naredbom TRUNCATE
-- (UPDATE/DELETE su već zabranjeni okidačima iz 01_osnova.sql). Isto kao Pedagog.
-- Dio PSIH_1_BAZA.sql; za postojeću bazu pokreće se samostalno. Idempotentno.
-- Povrat: drop trigger … on psih.<tabela> (tri okidača niže).
-- =====================================================================
drop trigger if exists trag_bez_truncate on psih.revizorski_trag;
create trigger trag_bez_truncate before truncate on psih.revizorski_trag
  for each statement execute function psih.zabrani_izmjenu();
drop trigger if exists snimci_bez_truncate on psih.izvjestaj_snimci;
create trigger snimci_bez_truncate before truncate on psih.izvjestaj_snimci
  for each statement execute function psih.zabrani_izmjenu();
drop trigger if exists izvjestaji_bez_truncate on psih.izvjestaji;
create trigger izvjestaji_bez_truncate before truncate on psih.izvjestaji
  for each statement execute function psih.zabrani_izmjenu();
