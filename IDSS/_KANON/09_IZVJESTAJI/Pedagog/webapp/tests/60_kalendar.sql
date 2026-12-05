\i 00_pomocno.sql
-- Školski kalendar 2026/2027 (migracija 005): pristup, sadržaj, neradni dani i rokovi. Samo sintetički korisnici.
\echo === Školski kalendar
do $$ declare r jsonb; begin
  perform t.kao('00000000-0000-0000-0000-0000000000a1');
  r := public.idss_kalendar();
  perform t.ok((r ->> 'ok')::boolean, 'pedagog čita školski kalendar');
  perform t.ok(jsonb_array_length(r -> 'stavke') = 74, 'kalendar ima 74 stavke (IDSS + predškolska grupa)');
  perform t.ok(not exists (select 1 from jsonb_array_elements(r -> 'stavke') s where s ->> 'ustanova' not in ('IDSS', 'IDSS_PREDSKOLSKA')),
               'Pedagog ne vidi datume vrtića IMH');
  perform t.ok(exists (select 1 from jsonb_array_elements(r -> 'stavke') s where s ->> 'ustanova' = 'IDSS_PREDSKOLSKA'),
               'Pedagog vidi datume predškolske grupe');
  perform t.ok(exists (select 1 from jsonb_array_elements(r -> 'stavke') s
                        where s ->> 'naziv' = 'Prvi dan škole' and s ->> 'od' = '2026-09-01' and s ->> 'ustanova' = 'IDSS'),
               'prvi dan škole 1. 9. 2026.');
  perform t.ok((select bool_and((s ->> 'od') <= (s ->> 'do')) from jsonb_array_elements(r -> 'stavke') s), 'svaka stavka: od <= do');
  perform t.ok((r -> 'stavke' -> 0 ->> 'od') <= (r -> 'stavke' -> 1 ->> 'od'), 'stavke su poredane po datumu');

  perform t.kao('00000000-0000-0000-0000-0000000000a2');
  perform t.ok((public.idss_kalendar() ->> 'ok')::boolean, 'direktor čita školski kalendar');
  perform t.kao('00000000-0000-0000-0000-0000000000a4');
  perform t.ok(public.idss_kalendar() ->> 'kod' = 'NEOVLASTEN', 'račun bez profila ne čita kalendar');
  perform t.kao(null);
  perform t.ok(public.idss_kalendar() ->> 'kod' = 'NEOVLASTEN', 'neprijavljen ne čita kalendar');
end $$;

\echo === Prava nad tabelom i funkcijom
do $$ begin
  perform t.ok(not has_table_privilege('authenticated', 'public.kalendar', 'select'), 'klijent ne čita tabelu kalendara direktno');
  perform t.ok(not has_table_privilege('anon', 'public.kalendar', 'select'), 'anonimni ne čita tabelu kalendara');
  perform t.ok(not has_function_privilege('anon', 'public.idss_kalendar()', 'execute'), 'anonimni ne poziva idss_kalendar');
  perform t.ok((select relrowsecurity from pg_class where oid = 'public.kalendar'::regclass), 'RLS uključen na tabeli kalendara');
end $$;

\echo === Neradni dani i rokovi (neradni su samo praznici)
do $$ begin
  perform t.ok((select count(*) from public.neradni_dani where datum between '2026-09-01' and '2027-08-31'
                  and datum <> '2026-10-05') = 12, '12 praznika u školskoj godini');
  perform t.ok(exists (select 1 from public.neradni_dani where datum = '2026-10-05' and naziv = 'Testni neradni dan'),
               'postojeći neradni dan ostaje');
  perform t.ok(not interno.radni_dan('2027-03-01'), '1. 3. 2027. (Dan nezavisnosti) nije radni dan');
  perform t.ok(not interno.radni_dan('2026-12-25'), '25. 12. 2026. nije radni dan');
  perform t.ok(interno.radni_dan('2026-12-28'), 'zimski raspust nije neradni dan za osoblje (28. 12. radni)');
  perform t.ok(interno.radni_dan('2026-10-19'), 'jesenji raspust nije neradni dan (19. 10. radni)');
  perform t.ok(interno.radni_dan('2026-09-25'), 'stručno usavršavanje je radni dan (25. 9.)');
  perform t.ok(interno.dodaj_radne_dane('2026-12-24', 1) = '2026-12-28', 'rok dopune preskače Božić i vikend');
  perform t.ok(interno.dodaj_radne_dane('2027-02-26', 1) = '2027-03-02', 'rok dopune preskače 1. 3. 2027.');
  perform t.ok(interno.rok_podnosenja(2026, 11) = '2026-12-07', 'rok za novembar: 7. 12. 2026. (5. 12. je subota)');
end $$;

\echo === Ponovno pokretanje migracije ne mijenja postojeće podatke
update public.neradni_dani set naziv = 'Naziv koji je unio direktor' where datum = '2026-11-25';
\i ../supabase/005_kalendar.sql
do $$ begin
  perform t.ok((select naziv from public.neradni_dani where datum = '2026-11-25') = 'Naziv koji je unio direktor',
               'postojeći naziv neradnog dana nije prepisan');
  perform t.ok((select count(*) from public.kalendar) = 74, 'ponovno pokretanje ne udvostručuje stavke');
end $$;
\echo === KRAJ 60_kalendar
