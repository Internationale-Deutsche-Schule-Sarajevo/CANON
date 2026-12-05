-- =====================================================================
-- IDSS Pedagoško vodstvo — POVRAT migracije 007 (stanje 001–006).
-- Uklanja okidače nepromjenjivosti i vraća definicije spremi_nacrt i registar_upis iz 006.
-- Ne dira podatke ni prava pristupa. Pokreće se kao vlasnik baze, samo uz odobrenje direktora.
-- =====================================================================
begin;

drop trigger if exists snimci_nepromjenjivi on lider.izvjestaj_snimci;
drop trigger if exists snimci_bez_truncate on lider.izvjestaj_snimci;
drop trigger if exists trag_nepromjenjiv on lider.revizorski_trag;
drop trigger if exists trag_bez_truncate on lider.revizorski_trag;
drop trigger if exists izvjestaj_zastita on lider.izvjestaji;
drop trigger if exists izvjestaj_bez_truncate on lider.izvjestaji;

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
  v_id uuid := nullif(p_podatak #>> '{id}', '');
  v_godina int := nullif(p_podatak #>> '{godina}', '')::int;
  v_mjesec int := nullif(p_podatak #>> '{mjesec}', '')::int;
  v_tekst text;
begin
  if v_rola is null then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Pristup nije dozvoljen.'); end if;
  if v_rola not in ('lider','direktor','admin') then return jsonb_build_object('ok', false, 'kod', 'NEOVLASTEN', 'poruka', 'Samo lider i direktor unose podatke.'); end if;
  if p_podatak is null or jsonb_typeof(p_podatak) <> 'object' then
    return jsonb_build_object('ok', false, 'kod', 'PARAMETAR', 'poruka', 'Podatak nije ispravan.'); end if;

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
  return jsonb_build_object('ok', true, 'kod', 'U_REDU', 'poruka', 'Zapis je sačuvan.', 'id', v_id);
end $function$
;

drop function if exists lider.json_dubina(jsonb, int);
drop function if exists lider.zastita_izvjestaja();
drop function if exists lider.zabrani_izmjenu();

commit;
