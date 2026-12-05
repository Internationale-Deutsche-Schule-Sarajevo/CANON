-- =====================================================================
-- IDSS Pedagoško vodstvo — 007 ZAŠTITA PODATAKA I PROVJERA UNOSA (paket A, 05.12.2026.)
-- Nalazi stres-testa (IZVJESTAJ_STRES_TEST_SVE_TRI_APLIKACIJE_2026-12-05.md):
--   S-1  revizorski trag i snimci podnesenih izvještaja nepromjenjivi su i u samoj bazi
--        (kao Pedagog i Psiholog); odobren/zaključan izvještaj ne može se prepraviti ni
--        direktnim SQL-om; podnesen izvještaj se ne briše.
--   N-1  ograničenje veličine nacrta (256 KB, dubina 10) i zapisa registra (64 KB).
--   N-2  upis u registre provjerava tipove i vraća poruku uz polje umjesto sirove greške.
-- Ne mijenja postojeće podatke ni prava pristupa. Pokreće se POSLIJE 001–006. Idempotentno.
-- Povrat: supabase/007_povrat.sql.
-- =====================================================================

-- ---------- S-1: nepromjenjivost ----------
create or replace function lider.zabrani_izmjenu() returns trigger
language plpgsql set search_path = lider, pg_temp as $$
begin
  raise exception 'Zapis je nepromjenjiv (%.%).', tg_table_schema, tg_table_name using errcode = '42501';
end $$;

create or replace function lider.zastita_izvjestaja() returns trigger
language plpgsql set search_path = lider, pg_temp as $$
begin
  if tg_op = 'DELETE' then
    if old.status <> 'nacrt' or old.ciklus > 0 then
      raise exception 'Podneseni izvještaj se ne briše.' using errcode = '42501';
    end if;
    return old;
  end if;
  if old.status = 'zakljucan' then
    raise exception 'Zaključan izvještaj se ne mijenja.' using errcode = '42501';
  end if;
  if old.status = 'odobren' and (new.status <> 'zakljucan' or new.sadrzaj is distinct from old.sadrzaj
      or new.direktor_ocjena is distinct from old.direktor_ocjena or new.ciklus <> old.ciklus) then
    raise exception 'Odobren izvještaj se samo zaključava.' using errcode = '42501';
  end if;
  if old.status = 'podnesen' and new.sadrzaj is distinct from old.sadrzaj then
    raise exception 'Sadržaj podnesenog izvještaja se ne mijenja.' using errcode = '42501';
  end if;
  return new;
end $$;

revoke all on function lider.zabrani_izmjenu() from public;
revoke all on function lider.zastita_izvjestaja() from public;

drop trigger if exists snimci_nepromjenjivi on lider.izvjestaj_snimci;
create trigger snimci_nepromjenjivi before update or delete on lider.izvjestaj_snimci
  for each row execute function lider.zabrani_izmjenu();
drop trigger if exists snimci_bez_truncate on lider.izvjestaj_snimci;
create trigger snimci_bez_truncate before truncate on lider.izvjestaj_snimci
  for each statement execute function lider.zabrani_izmjenu();

drop trigger if exists trag_nepromjenjiv on lider.revizorski_trag;
create trigger trag_nepromjenjiv before update or delete on lider.revizorski_trag
  for each row execute function lider.zabrani_izmjenu();
drop trigger if exists trag_bez_truncate on lider.revizorski_trag;
create trigger trag_bez_truncate before truncate on lider.revizorski_trag
  for each statement execute function lider.zabrani_izmjenu();

drop trigger if exists izvjestaj_zastita on lider.izvjestaji;
create trigger izvjestaj_zastita before update or delete on lider.izvjestaji
  for each row execute function lider.zastita_izvjestaja();
drop trigger if exists izvjestaj_bez_truncate on lider.izvjestaji;
create trigger izvjestaj_bez_truncate before truncate on lider.izvjestaji
  for each statement execute function lider.zabrani_izmjenu();

-- ---------- N-1: dubina JSON-a (zaustavlja se na granica+1) ----------
create or replace function lider.json_dubina(j jsonb, granica int) returns int
language sql immutable set search_path = lider, pg_temp as $$
  with recursive t(v, d) as (
    select j, 1
    union all
    select e.value, t.d + 1 from t,
      lateral (select value from jsonb_each(case when jsonb_typeof(t.v) = 'object' then t.v end)
               union all
               select value from jsonb_array_elements(case when jsonb_typeof(t.v) = 'array' then t.v end)) e
    where t.d <= granica)
  select max(d) from t $$;
revoke all on function lider.json_dubina(jsonb, int) from public;

CREATE OR REPLACE FUNCTION lider.idss_pv_spremi_nacrt(p_godina integer, p_mjesec integer, p_sadrzaj jsonb, p_revizija integer, p_zahtjev uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'lider', 'pg_temp'
AS $function$
declare
  v_rola text := lider.trenutna_uloga();
  v_izv lider.izvjestaji%rowtype;
begin
  if v_rola is null then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Pristup nije dozvoljen.'); end if;
  if v_rola not in ('lider','direktor') then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Samo lider i direktor uređuju nacrt.'); end if;
  if p_godina is null or p_mjesec is null or p_mjesec not between 1 and 12 then
    return jsonb_build_object('ok', false, 'kod', 'PARAMETAR', 'poruka', 'Neispravan period.'); end if;
  if p_sadrzaj is null or jsonb_typeof(p_sadrzaj) <> 'object' then
    return jsonb_build_object('ok', false, 'kod', 'PARAMETAR', 'poruka', 'Sadržaj nije ispravan.'); end if;
  -- 007 (N-1): ograničenje veličine i dubine (kao Psiholog: 256 KB)
  if pg_column_size(p_sadrzaj) > 262144 then
    return jsonb_build_object('ok', false, 'kod', 'PREVELIK_UNOS', 'poruka', 'Izvještaj je prevelik. Skratite tekstove i pokušajte ponovo.'); end if;
  if lider.json_dubina(p_sadrzaj, 10) > 10 then
    return jsonb_build_object('ok', false, 'kod', 'PARAMETAR', 'poruka', 'Sadržaj nije ispravan (previše ugniježđen).'); end if;

  select * into v_izv from lider.izvjestaji where godina = p_godina and mjesec = p_mjesec for update;
  if v_izv.id is null then
    insert into lider.izvjestaji (autor_id, godina, mjesec, status, sadrzaj, revizija, posljednji_zahtjev, rok_podnosenja)
    values (auth.uid(), p_godina, p_mjesec, 'nacrt', p_sadrzaj, 1, p_zahtjev, lider.rok_podnosenja(p_godina, p_mjesec))
    returning * into v_izv;
  else
    if v_izv.status not in ('nacrt','vracen') then
      return jsonb_build_object('ok', false, 'kod', 'ZAKLJUCANO', 'poruka', 'Izvještaj je predat i ne može se tiho mijenjati.');
    end if;
    if p_revizija is distinct from v_izv.revizija then
      return jsonb_build_object('ok', false, 'kod', 'ZASTARJELO', 'poruka', 'Nacrt je istovremeno izmijenjen. Osvježite stranicu i spojite izmjene.');
    end if;
    if p_zahtjev is not null and p_zahtjev = v_izv.posljednji_zahtjev then
      return jsonb_build_object('ok', true, 'kod', 'VEC_SAUVANO', 'poruka', 'Zahtjev je već obrađen.', 'revizija', v_izv.revizija);
    end if;
    update lider.izvjestaji set sadrzaj = p_sadrzaj, revizija = revizija + 1, posljednji_zahtjev = p_zahtjev,
           azuriran = now(), rok_dopune = case when v_izv.status = 'vracen' then v_izv.rok_dopune else null end
    where id = v_izv.id returning * into v_izv;
  end if;

  insert into lider.revizorski_trag (aktor_id, akcija, entitet, entitet_id, sazetak)
  values (auth.uid(), 'SPREMI_NACRT', 'izvjestaj', v_izv.id::text,
          jsonb_build_object('godina', p_godina, 'mjesec', p_mjesec, 'revizija', v_izv.revizija));
  return jsonb_build_object('ok', true, 'kod', 'U_REDU', 'poruka', 'Nacrt je sačuvan.', 'revizija', v_izv.revizija);
end $function$
;

CREATE OR REPLACE FUNCTION lider.idss_pv_registar_upis(p_tabela text, p_podatak jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'lider', 'pg_temp'
AS $function$
declare
  v_rola text := lider.trenutna_uloga();
  v_id uuid;
  v_godina int;
  v_mjesec int;
  v_tekst text;
  v_polje text;
  v_tip text;
  v_ogr text;
  v_kol text;
begin
  if v_rola is null then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Pristup nije dozvoljen.'); end if;
  if v_rola not in ('lider','direktor','admin') then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Samo lider i direktor unose podatke.'); end if;
  if p_podatak is null or jsonb_typeof(p_podatak) <> 'object' then
    return jsonb_build_object('ok', false, 'kod', 'PARAMETAR', 'poruka', 'Podatak nije ispravan.'); end if;
  -- 007 (N-1): ograničenje veličine jednog zapisa
  if pg_column_size(p_podatak) > 65536 then
    return jsonb_build_object('ok', false, 'kod', 'PREVELIK_UNOS', 'poruka', 'Zapis je prevelik. Skratite tekstove i pokušajte ponovo.'); end if;
  -- 007 (N-2): provjera tipova prije upisa, s porukom uz polje (umjesto „Greška na serveru“)
  for v_polje, v_tip in select k, t from (values
      ('datum','date'),('rok','date'),('rok_koraka','date'),('naredni_termin','date'),('pocetak','date'),('pregled','date'),
      ('datum_plan','date'),('datum_real','date'),('datum_uocen','date'),('datum_zatvaranja','date'),
      ('godina','integer'),('mjesec','integer'),('trajanje_min','integer'),('stvarno','numeric'),
      ('planirano','boolean'),('kritican_propust','boolean'),('id','uuid')) v(k, t)
  loop
    -- svaki tip ima zaseban poziv: pg_input_is_valid pamti tip s prvog poziva na istom mjestu u kodu
    if nullif(p_podatak ->> v_polje, '') is not null and not (case v_tip
         when 'date'    then pg_input_is_valid(p_podatak ->> v_polje, 'date')
         when 'integer' then pg_input_is_valid(p_podatak ->> v_polje, 'integer')
         when 'numeric' then pg_input_is_valid(p_podatak ->> v_polje, 'numeric')
         when 'boolean' then pg_input_is_valid(p_podatak ->> v_polje, 'boolean')
         else                pg_input_is_valid(p_podatak ->> v_polje, 'uuid') end) then
      return jsonb_build_object('ok', false, 'kod', 'VALIDACIJA', 'polje', v_polje, 'poruka', format('Polje „%s“ nije ispravno: %s.', v_polje,
        case v_tip when 'date' then 'očekuje se postojeći datum (GGGG-MM-DD)' when 'integer' then 'očekuje se cijeli broj'
                   when 'numeric' then 'očekuje se broj' when 'boolean' then 'očekuje se da ili ne' else 'neispravna oznaka zapisa' end));
    end if;
  end loop;
  v_id := nullif(p_podatak #>> '{id}', '');
  v_godina := nullif(p_podatak #>> '{godina}', '')::int;
  v_mjesec := nullif(p_podatak #>> '{mjesec}', '')::int;

  begin

  case p_tabela
    when 'aktivnosti' then
      if v_rola = 'admin' then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Admin ne unosi operativne podatke.'); end if;
      if v_godina is null or v_mjesec not between 1 and 12 then
        return jsonb_build_object('ok', false, 'kod', 'PARAMETAR', 'poruka', 'Godina i mjesec su obavezni.'); end if;
      v_tekst := coalesce(p_podatak #>> '{naslov}', '');
      if char_length(btrim(v_tekst)) < 3 then
        return jsonb_build_object('ok', false, 'kod', 'VALIDACIJA', 'poruka', 'Naslov je obavezan (najmanje 3 znaka).'); end if;
      if v_id is null then
        insert into lider.aktivnosti (autor_id, godina, mjesec, ustanova, vrsta, planirano, naslov, opis, datum, dokaz, kpi_kod)
        values (auth.uid(), v_godina, v_mjesec,
                coalesce(p_podatak #>> '{ustanova}', 'ZAJEDNICKO'),
                coalesce(p_podatak #>> '{vrsta}', 'DRUGO'),
                coalesce((p_podatak #>> '{planirano}')::boolean, false),
                btrim(v_tekst), nullif(p_podatak #>> '{opis}', ''), nullif(p_podatak #>> '{datum}', '')::date,
                nullif(p_podatak #>> '{dokaz}', ''), nullif(p_podatak #>> '{kpi_kod}', ''))
        returning aktivnosti.id into v_id;
      else
        update lider.aktivnosti set ustanova = coalesce(p_podatak #>> '{ustanova}', ustanova),
               vrsta = coalesce(p_podatak #>> '{vrsta}', vrsta),
               planirano = coalesce((p_podatak #>> '{planirano}')::boolean, planirano),
               naslov = btrim(v_tekst), opis = nullif(p_podatak #>> '{opis}', ''),
               datum = nullif(p_podatak #>> '{datum}', '')::date,
               dokaz = nullif(p_podatak #>> '{dokaz}', ''),
               kpi_kod = nullif(p_podatak #>> '{kpi_kod}', ''), azuriran = now()
        where id = v_id returning aktivnosti.id into v_id;
        if v_id is null then return jsonb_build_object('ok', false, 'kod', 'NE_POSTOJI', 'poruka', 'Zapis ne postoji.'); end if;
      end if;
    when 'kpi_rezultati' then
      if v_rola = 'admin' then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Admin ne unosi operativne podatke.'); end if;
      if v_godina is null or v_mjesec not between 1 and 12 or coalesce(p_podatak #>> '{kod}', '') = '' then
        return jsonb_build_object('ok', false, 'kod', 'PARAMETAR', 'poruka', 'KPI kod, godina i mjesec su obavezni.'); end if;
      insert into lider.kpi_rezultati (kod, ustanova, godina, mjesec, stvarno, znak, dokaz, razlog, korektivna_mjera, odgovorna, rok, kritican_propust, autor_id)
      values (p_podatak #>> '{kod}',
              coalesce(p_podatak #>> '{ustanova}', 'ZAJEDNICKO'), v_godina, v_mjesec,
              nullif(p_podatak #>> '{stvarno}', '')::numeric,
              coalesce(p_podatak #>> '{znak}', 'OK'),
              nullif(p_podatak #>> '{dokaz}', ''), nullif(p_podatak #>> '{razlog}', ''),
              nullif(p_podatak #>> '{korektivna_mjera}', ''), nullif(p_podatak #>> '{odgovorna}', ''),
              nullif(p_podatak #>> '{rok}', '')::date,
              coalesce((p_podatak #>> '{kritican_propust}')::boolean, false), auth.uid())
      on conflict (kod, ustanova, godina, mjesec) do update set
        stvarno = excluded.stvarno, znak = excluded.znak, dokaz = excluded.dokaz, razlog = excluded.razlog,
        korektivna_mjera = excluded.korektivna_mjera, odgovorna = excluded.odgovorna, rok = excluded.rok,
        kritican_propust = excluded.kritican_propust, azuriran = now()
      returning kpi_rezultati.id into v_id;
    when 'mentorske_sesije' then
      if v_rola = 'admin' then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Admin ne unosi operativne podatke.'); end if;
      if nullif(p_podatak #>> '{datum}', '')::date is null or coalesce(p_podatak #>> '{tema}', '') = ''
         or nullif(p_podatak #>> '{trajanje_min}', '')::int is null then
        return jsonb_build_object('ok', false, 'kod', 'VALIDACIJA', 'poruka', 'Datum, trajanje i tema su obavezni.'); end if;
      if v_id is null then
        insert into lider.mentorske_sesije (autor_id, osoba, ustanova, datum, trajanje_min, tema, cilj, dogovoreni_koraci, rok_koraka, naredni_termin, opazanja)
        values (auth.uid(), coalesce(p_podatak #>> '{osoba}', 'ADNANA_AGIC'),
                coalesce(p_podatak #>> '{ustanova}', 'IDSS'),
                (p_podatak #>> '{datum}')::date,
                (p_podatak #>> '{trajanje_min}')::int,
                btrim(p_podatak #>> '{tema}'), nullif(p_podatak #>> '{cilj}', ''),
                nullif(p_podatak #>> '{dogovoreni_koraci}', ''), nullif(p_podatak #>> '{rok_koraka}', '')::date,
                nullif(p_podatak #>> '{naredni_termin}', '')::date, nullif(p_podatak #>> '{opazanja}', ''))
        returning mentorske_sesije.id into v_id;
      else
        update lider.mentorske_sesije set osoba = coalesce(p_podatak #>> '{osoba}', osoba),
               ustanova = coalesce(p_podatak #>> '{ustanova}', ustanova),
               datum = (p_podatak #>> '{datum}')::date,
               trajanje_min = (p_podatak #>> '{trajanje_min}')::int,
               tema = btrim(p_podatak #>> '{tema}'), cilj = nullif(p_podatak #>> '{cilj}', ''),
               dogovoreni_koraci = nullif(p_podatak #>> '{dogovoreni_koraci}', ''),
               rok_koraka = nullif(p_podatak #>> '{rok_koraka}', '')::date,
               naredni_termin = nullif(p_podatak #>> '{naredni_termin}', '')::date,
               opazanja = nullif(p_podatak #>> '{opazanja}', ''), azuriran = now()
        where id = v_id returning mentorske_sesije.id into v_id;
        if v_id is null then return jsonb_build_object('ok', false, 'kod', 'NE_POSTOJI', 'poruka', 'Zapis ne postoji.'); end if;
      end if;
    when 'radionice' then
      if v_rola = 'admin' then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Admin ne unosi operativne podatke.'); end if;
      if nullif(p_podatak #>> '{datum}', '')::date is null or coalesce(p_podatak #>> '{tema}', '') = '' then
        return jsonb_build_object('ok', false, 'kod', 'VALIDACIJA', 'poruka', 'Datum i tema su obavezni.'); end if;
      if v_id is null then
        insert into lider.radionice (autor_id, ustanova, ciljna_grupa, tema, cilj, datum, evaluacija, primjena)
        values (auth.uid(), coalesce(p_podatak #>> '{ustanova}', 'ZAJEDNICKO'),
                coalesce(p_podatak #>> '{ciljna_grupa}', 'STRUCNO_OSOBLJE'),
                btrim(p_podatak #>> '{tema}'), nullif(p_podatak #>> '{cilj}', ''),
                (p_podatak #>> '{datum}')::date,
                nullif(p_podatak #>> '{evaluacija}', ''), nullif(p_podatak #>> '{primjena}', ''))
        returning radionice.id into v_id;
      else
        update lider.radionice set ustanova = coalesce(p_podatak #>> '{ustanova}', ustanova),
               ciljna_grupa = coalesce(p_podatak #>> '{ciljna_grupa}', ciljna_grupa),
               tema = btrim(p_podatak #>> '{tema}'), cilj = nullif(p_podatak #>> '{cilj}', ''),
               datum = (p_podatak #>> '{datum}')::date,
               evaluacija = nullif(p_podatak #>> '{evaluacija}', ''),
               primjena = nullif(p_podatak #>> '{primjena}', ''), azuriran = now()
        where id = v_id returning radionice.id into v_id;
        if v_id is null then return jsonb_build_object('ok', false, 'kod', 'NE_POSTOJI', 'poruka', 'Zapis ne postoji.'); end if;
      end if;
    when 'potencijali' then
      if v_rola = 'admin' then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Admin ne unosi operativne podatke.'); end if;
      if coalesce(p_podatak #>> '{oznaka}', '') = '' or coalesce(p_podatak #>> '{domen}', '') = ''
         or coalesce(p_podatak #>> '{cilj}', '') = '' then
        return jsonb_build_object('ok', false, 'kod', 'VALIDACIJA', 'poruka', 'Anonimizirana oznaka, domen i cilj su obavezni.'); end if;
      if v_id is null then
        insert into lider.potencijali (autor_id, ustanova, oznaka, domen, izvori, glas_djeteta, cilj, plan_obogacivanja, odgovorna, pocetak, pregled, status, dobrobit)
        values (auth.uid(), coalesce(p_podatak #>> '{ustanova}', 'IDSS'),
                btrim(p_podatak #>> '{oznaka}'), btrim(p_podatak #>> '{domen}'),
                nullif(p_podatak #>> '{izvori}', ''), nullif(p_podatak #>> '{glas_djeteta}', ''),
                btrim(p_podatak #>> '{cilj}'), nullif(p_podatak #>> '{plan_obogacivanja}', ''),
                nullif(p_podatak #>> '{odgovorna}', ''), nullif(p_podatak #>> '{pocetak}', '')::date,
                nullif(p_podatak #>> '{pregled}', '')::date,
                coalesce(p_podatak #>> '{status}', 'UOCAVANJE'), nullif(p_podatak #>> '{dobrobit}', ''))
        returning potencijali.id into v_id;
      else
        update lider.potencijali set ustanova = coalesce(p_podatak #>> '{ustanova}', ustanova),
               oznaka = btrim(p_podatak #>> '{oznaka}'), domen = btrim(p_podatak #>> '{domen}'),
               izvori = nullif(p_podatak #>> '{izvori}', ''), glas_djeteta = nullif(p_podatak #>> '{glas_djeteta}', ''),
               cilj = btrim(p_podatak #>> '{cilj}'), plan_obogacivanja = nullif(p_podatak #>> '{plan_obogacivanja}', ''),
               odgovorna = nullif(p_podatak #>> '{odgovorna}', ''),
               pocetak = nullif(p_podatak #>> '{pocetak}', '')::date,
               pregled = nullif(p_podatak #>> '{pregled}', '')::date,
               status = coalesce(p_podatak #>> '{status}', status),
               dobrobit = nullif(p_podatak #>> '{dobrobit}', ''), azuriran = now()
        where id = v_id returning potencijali.id into v_id;
        if v_id is null then return jsonb_build_object('ok', false, 'kod', 'NE_POSTOJI', 'poruka', 'Zapis ne postoji.'); end if;
      end if;
    when 'tranzicije_koraci' then
      if v_rola = 'admin' then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Admin ne unosi operativne podatke.'); end if;
      if coalesce(p_podatak #>> '{tranzicija}', '') = '' or coalesce(p_podatak #>> '{naziv}', '') = ''
         or v_godina is null then
        return jsonb_build_object('ok', false, 'kod', 'VALIDACIJA', 'poruka', 'Tranzicija, naziv i godina su obavezni.'); end if;
      if v_id is null then
        insert into lider.tranzicije_koraci (autor_id, tranzicija, godina, naziv, datum_plan, datum_real, status, dokaz, napomena)
        values (auth.uid(), p_podatak #>> '{tranzicija}', v_godina, btrim(p_podatak #>> '{naziv}'),
                nullif(p_podatak #>> '{datum_plan}', '')::date, nullif(p_podatak #>> '{datum_real}', '')::date,
                coalesce(p_podatak #>> '{status}', 'PLANIRANO'), nullif(p_podatak #>> '{dokaz}', ''),
                nullif(p_podatak #>> '{napomena}', ''))
        returning tranzicije_koraci.id into v_id;
      else
        update lider.tranzicije_koraci set tranzicija = coalesce(p_podatak #>> '{tranzicija}', tranzicija),
               godina = v_godina, naziv = btrim(p_podatak #>> '{naziv}'),
               datum_plan = nullif(p_podatak #>> '{datum_plan}', '')::date,
               datum_real = nullif(p_podatak #>> '{datum_real}', '')::date,
               status = coalesce(p_podatak #>> '{status}', status),
               dokaz = nullif(p_podatak #>> '{dokaz}', ''), napomena = nullif(p_podatak #>> '{napomena}', ''), azuriran = now()
        where id = v_id returning tranzicije_koraci.id into v_id;
        if v_id is null then return jsonb_build_object('ok', false, 'kod', 'NE_POSTOJI', 'poruka', 'Zapis ne postoji.'); end if;
      end if;
    when 'preporuke' then
      if v_rola = 'admin' then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Admin ne unosi operativne podatke.'); end if;
      if coalesce(p_podatak #>> '{oblast}', '') = '' or coalesce(p_podatak #>> '{izvor_fakat}', '') = ''
         or coalesce(p_podatak #>> '{opis_potrebe}', '') = '' or coalesce(p_podatak #>> '{mjera}', '') = ''
         or coalesce(p_podatak #>> '{odgovorna}', '') = '' then
        return jsonb_build_object('ok', false, 'kod', 'VALIDACIJA', 'poruka', 'Oblast, činjenica, potreba, mjera i odgovorna osoba su obavezni.'); end if;
      if v_id is null then
        insert into lider.preporuke (autor_id, ustanova, oblast, izvor_fakat, opis_potrebe, prioritet, mjera, odgovorna, rok, status, dokaz, razlog_statusa, datum_zatvaranja)
        values (auth.uid(), coalesce(p_podatak #>> '{ustanova}', 'ZAJEDNICKO'),
                btrim(p_podatak #>> '{oblast}'), btrim(p_podatak #>> '{izvor_fakat}'),
                btrim(p_podatak #>> '{opis_potrebe}'), coalesce(p_podatak #>> '{prioritet}', 'SREDNJI'),
                btrim(p_podatak #>> '{mjera}'), btrim(p_podatak #>> '{odgovorna}'),
                nullif(p_podatak #>> '{rok}', '')::date, coalesce(p_podatak #>> '{status}', 'OTVORENA'),
                nullif(p_podatak #>> '{dokaz}', ''), nullif(p_podatak #>> '{razlog_statusa}', ''),
                nullif(p_podatak #>> '{datum_zatvaranja}', '')::date)
        returning preporuke.id into v_id;
      else
        update lider.preporuke set ustanova = coalesce(p_podatak #>> '{ustanova}', ustanova),
               oblast = btrim(p_podatak #>> '{oblast}'), izvor_fakat = btrim(p_podatak #>> '{izvor_fakat}'),
               opis_potrebe = btrim(p_podatak #>> '{opis_potrebe}'),
               prioritet = coalesce(p_podatak #>> '{prioritet}', prioritet),
               mjera = btrim(p_podatak #>> '{mjera}'), odgovorna = btrim(p_podatak #>> '{odgovorna}'),
               rok = nullif(p_podatak #>> '{rok}', '')::date,
               status = coalesce(p_podatak #>> '{status}', status),
               dokaz = nullif(p_podatak #>> '{dokaz}', ''),
               razlog_statusa = nullif(p_podatak #>> '{razlog_statusa}', ''),
               datum_zatvaranja = nullif(p_podatak #>> '{datum_zatvaranja}', '')::date, azuriran = now()
        where id = v_id returning preporuke.id into v_id;
        if v_id is null then return jsonb_build_object('ok', false, 'kod', 'NE_POSTOJI', 'poruka', 'Zapis ne postoji.'); end if;
      end if;
    when 'rizici' then
      if v_rola = 'admin' then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Admin ne unosi operativne podatke.'); end if;
      if coalesce(p_podatak #>> '{opis}', '') = '' then
        return jsonb_build_object('ok', false, 'kod', 'VALIDACIJA', 'poruka', 'Opis rizika je obavezan.'); end if;
      if v_id is null then
        insert into lider.rizici (autor_id, ustanova, kategorija, opis, datum_uocen, status, odgovorna, sljedeci_korak, rok, protokol_ref)
        values (auth.uid(), coalesce(p_podatak #>> '{ustanova}', 'ZAJEDNICKO'),
                coalesce(p_podatak #>> '{kategorija}', 'PRIORITETNO'), btrim(p_podatak #>> '{opis}'),
                coalesce(nullif(p_podatak #>> '{datum_uocen}', '')::date, current_date),
                coalesce(p_podatak #>> '{status}', 'OTVOREN'), nullif(p_podatak #>> '{odgovorna}', ''),
                nullif(p_podatak #>> '{sljedeci_korak}', ''), nullif(p_podatak #>> '{rok}', '')::date,
                nullif(p_podatak #>> '{protokol_ref}', ''))
        returning rizici.id into v_id;
      else
        update lider.rizici set ustanova = coalesce(p_podatak #>> '{ustanova}', ustanova),
               kategorija = coalesce(p_podatak #>> '{kategorija}', kategorija),
               opis = btrim(p_podatak #>> '{opis}'),
               datum_uocen = coalesce(nullif(p_podatak #>> '{datum_uocen}', '')::date, datum_uocen),
               status = coalesce(p_podatak #>> '{status}', status),
               odgovorna = nullif(p_podatak #>> '{odgovorna}', ''),
               sljedeci_korak = nullif(p_podatak #>> '{sljedeci_korak}', ''),
               rok = nullif(p_podatak #>> '{rok}', '')::date,
               protokol_ref = nullif(p_podatak #>> '{protokol_ref}', ''), azuriran = now()
        where id = v_id returning rizici.id into v_id;
        if v_id is null then return jsonb_build_object('ok', false, 'kod', 'NE_POSTOJI', 'poruka', 'Zapis ne postoji.'); end if;
      end if;
    when 'pregledi' then
      if v_rola = 'admin' then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Admin ne unosi operativne podatke.'); end if;
      if nullif(p_podatak #>> '{datum}', '')::date is null or coalesce(p_podatak #>> '{vrsta}', '') = '' then
        return jsonb_build_object('ok', false, 'kod', 'VALIDACIJA', 'poruka', 'Vrsta i datum pregleda su obavezni.'); end if;
      insert into lider.pregledi (autor_id, vrsta, datum, obuhvat, procjena, rezultati, problemi, korekcije, odluke, sljedeci_ciljevi)
      values (auth.uid(), p_podatak #>> '{vrsta}', (p_podatak #>> '{datum}')::date,
              nullif(p_podatak #>> '{obuhvat}', ''), nullif(p_podatak #>> '{procjena}', ''),
              nullif(p_podatak #>> '{rezultati}', ''), nullif(p_podatak #>> '{problemi}', ''),
              nullif(p_podatak #>> '{korekcije}', ''), nullif(p_podatak #>> '{odluke}', ''),
              nullif(p_podatak #>> '{sljedeci_ciljevi}', ''))
      on conflict (vrsta) do update set datum = excluded.datum, obuhvat = excluded.obuhvat,
        procjena = excluded.procjena, rezultati = excluded.rezultati, problemi = excluded.problemi,
        korekcije = excluded.korekcije, odluke = excluded.odluke, sljedeci_ciljevi = excluded.sljedeci_ciljevi
      returning pregledi.id into v_id;
    else
      return jsonb_build_object('ok', false, 'kod', 'TABELA', 'poruka', 'Nepoznata tabela.');
  end case;

  insert into lider.revizorski_trag (aktor_id, akcija, entitet, entitet_id, sazetak)
  values (auth.uid(), 'UPIS', p_tabela, v_id::text,
          jsonb_build_object('id', v_id, 'godina', v_godina, 'mjesec', v_mjesec));
  exception when check_violation or foreign_key_violation or not_null_violation or unique_violation
                 or numeric_value_out_of_range or string_data_right_truncation or datetime_field_overflow
                 or invalid_datetime_format or invalid_text_representation then
    get stacked diagnostics v_ogr = constraint_name, v_kol = column_name;
    return jsonb_build_object('ok', false, 'kod', 'VALIDACIJA', 'poruka',
      case
        when v_ogr = 'kpi_rezultati_kod_ustanova_fkey' then 'KPI kod ne postoji za odabranu ustanovu.'
        when v_ogr like '%_fkey' then 'Povezani podatak ne postoji.'
        when v_ogr like '%_check' then format('Vrijednost polja „%s“ nije dozvoljena (provjerite dužinu, raspon ili izbor).',
                                              regexp_replace(regexp_replace(v_ogr, '^' || p_tabela || '_', ''), '_check$', ''))
        when coalesce(v_kol, '') <> '' then format('Polje „%s“ je obavezno.', v_kol)
        when v_ogr is not null and v_ogr <> '' then 'Takav zapis već postoji.'
        else 'Neka vrijednost je izvan dozvoljenog raspona.'
      end);
  end;

  return jsonb_build_object('ok', true, 'kod', 'U_REDU', 'poruka', 'Zapis je sačuvan.', 'id', v_id);
end $function$
;
