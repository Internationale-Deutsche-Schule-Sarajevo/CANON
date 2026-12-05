-- =====================================================================
-- IDSS Pedagoško vodstvo — POVRAT migracije 008 (školski kalendar).
-- Uklanja ekran-podršku kalendara (RPC i tabelu). Neradni dani upisani u lider.neradni_dani
-- NAMJERNO ostaju (od njih zavise rokovi); brišu se samo uz posebno odobrenje direktora.
-- Pokreće se kao vlasnik baze, samo uz odobrenje direktora.
-- =====================================================================
begin;
drop function if exists public.idss_pv_kalendar();
drop function if exists lider.idss_pv_kalendar();
drop table if exists lider.kalendar;
notify pgrst, 'reload schema';
commit;
