/* =====================================================================
   LOGIKA — konstante, pravila prikaza, datumi, KPI pragovi.
   Poslovna pravila provjerava server; ova kopija služi samo za prikaz.
   ===================================================================== */
const L = (() => {
  'use strict';

  const ULOGE = ['lider', 'direktor', 'admin'];
  const USTANOVE = ['IDSS', 'IMH', 'ZAJEDNICKO'];
  const USTANOVAX = { IDSS: 'IDSS (škola)', IMH: 'IMH (Montessori)', ZAJEDNICKO: 'Zajedničko' };

  const STATUS_IZV = {
    nacrt:    { t: 'Nacrt',              c: 'sivo' },
    podnesen: { t: 'Podnesen',           c: 'plavo' },
    vracen:   { t: 'Vraćen na doradu',   c: 'crveno' },
    odobren:  { t: 'Odobren',            c: 'zeleno' },
    zakljucan:{ t: 'Zaključan',          c: 'sivo' }
  };

  const STATUS_PREP = {
    OTVORENA: { t: 'Otvorena', c: 'sivo' },
    U_TOKU: { t: 'U toku', c: 'plavo' },
    CEKA_ODLUKU: { t: 'Čeka odluku uprave', c: 'zuto' },
    BLOKIRANA: { t: 'Blokirana', c: 'crveno' },
    ZAVRSENA_CEKA_PROVJERU: { t: 'Završena — čeka provjeru', c: 'zuto' },
    PROVJERENA_ZATVORENA: { t: 'Provjerena i zatvorena', c: 'zeleno' },
    OTKAZANA_UZ_RAZLOG: { t: 'Obustavljena uz razlog', c: 'sivo' }
  };

  const KATEGORIJA_RIZIKA = {
    RUTINSKO: { t: 'Rutinsko — redovno praćenje', c: 'sivo' },
    PRIORITETNO: { t: 'Prioritetno — pravovremena procjena', c: 'zuto' },
    HITNO: { t: 'Hitno — neposredno postupanje', c: 'crveno' },
    ZASTITA_DJETETA: { t: 'Zaštita djeteta / zakonska usklađenost — ODMAH', c: 'crveno' }
  };

  const OSOBE = {
    ADNANA_AGIC: { t: 'Adnana Agić', ustanova: 'IDSS' },
    AMINA_HRUSTEMOVIC: { t: 'Amina Hrustemović', ustanova: 'IMH' }
  };

  const TRANZICIJE = {
    IMH_PREDSKOLSKA: 'IMH → IDSS predškolska grupa',
    PRED_SKOSKA_I_RAZRED: 'IDSS predškolska grupa → I razred',
    IX_SREDNJA: 'IDSS IX razred → srednja škola'
  };

  const VRSTE_AKTIVNOSTI = {
    OPAZANJE: 'Opažanje nastave/odgojnog rada', KONSULTACIJA: 'Konsultacija sa stručnim radnikom',
    PODRSKA: 'Podrška učenicima/djeci (agregirano)', PREVENTIVA: 'Preventivna aktivnost',
    RODITELJI: 'Saradnja s roditeljima', MENTORSTVO: 'Mentorstvo', ORIJENTACIJA: 'Profesionalna orijentacija',
    TRANZICIJA: 'Tranzicijska aktivnost', POTENCIJALI: 'Razvoj potencijala',
    ADMINISTRACIJA: 'Administracija/dokumentovanje', DRUGO: 'Drugo'
  };

  const MJESECI = ['januar','februar','mart','april','maj','juni','juli','august','septembar','oktobar','novembar','decembar'];

  /* Celine mjesečnog izvještaja A–N (mandat §5.3) */
  const SEKCIJE = [
    { kod: 'B', naziv: 'Sažetak mjeseca', polja: [
      { k: 'postignuca', n: 'Najvažnija realizovana postignuća', tip: 'tekst', obavezno: true },
      { k: 'zapazanja', n: 'Ključna zapažanja', tip: 'tekst' },
      { k: 'rizici_sazetak', n: 'Najvažniji problemi i rizici', tip: 'tekst' },
      { k: 'promjene', n: 'Promjene u odnosu na prethodni mjesec', tip: 'tekst' },
      { k: 'odluke_uprave', n: 'Odluke ili podrška potrebna od uprave', tip: 'tekst' },
      { k: 'prioriteti', n: 'Prioriteti za naredni mjesec (3–7)', tip: 'tekst', obavezno: true }
    ]},
    { kod: 'C', naziv: 'IDSS — mjesečni pregled', polja: [
      { k: 'prioriteti', n: 'Planirani prioriteti', tip: 'tekst' },
      { k: 'realizovano', n: 'Realizovane pedagoške aktivnosti', tip: 'tekst' },
      { k: 'opazanja', n: 'Posjete/opažanja nastave', tip: 'tekst' },
      { k: 'konsultacije', n: 'Konsultacije s nastavnicima', tip: 'tekst' },
      { k: 'podrska', n: 'Individualna i grupna podrška učenicima (agregirano)', tip: 'tekst' },
      { k: 'preventiva', n: 'Preventivne aktivnosti', tip: 'tekst' },
      { k: 'roditelji', n: 'Saradnja s roditeljima', tip: 'tekst' },
      { k: 'mentorstvo', n: 'Mentorstvo — Adnana Agić', tip: 'tekst' },
      { k: 'tranzicije', n: 'Tranzicije (predškolska → I razred; IX → srednja)', tip: 'tekst' },
      { k: 'dogovori', n: 'Stanje realizacije prethodnih dogovora', tip: 'tekst' },
      { k: 'procjena_statusa', n: 'Procjena pedagoškog statusa IDSS-a', tip: 'tekst' }
    ]},
    { kod: 'D', naziv: 'IMH — mjesečni pregled', polja: [
      { k: 'prioriteti', n: 'Planirani prioriteti', tip: 'tekst' },
      { k: 'realizovano', n: 'Realizovane pedagoške aktivnosti', tip: 'tekst' },
      { k: 'opazanja', n: 'Posmatranje odgojno-obrazovnog rada', tip: 'tekst' },
      { k: 'konsultacije', n: 'Konsultacije s odgajateljima', tip: 'tekst' },
      { k: 'adaptacija', n: 'Praćenje adaptacije', tip: 'tekst' },
      { k: 'preventiva', n: 'Preventivne i razvojne aktivnosti', tip: 'tekst' },
      { k: 'roditelji', n: 'Saradnja s roditeljima', tip: 'tekst' },
      { k: 'mentorstvo', n: 'Mentorstvo — Amina Hrustemović', tip: 'tekst' },
      { k: 'tranzicija', n: 'Tranzicija IMH → IDSS predškolska grupa', tip: 'tekst' },
      { k: 'dogovori', n: 'Stanje realizacije prethodnih dogovora', tip: 'tekst' },
      { k: 'procjena_statusa', n: 'Procjena pedagoškog statusa IMH-a', tip: 'tekst' }
    ]},
    { kod: 'F', naziv: 'Mentorstvo i razvoj stručnih saradnika', polja: [
      { k: 'adic', n: 'Rad s Adnanom Agić (IDSS)', tip: 'tekst' },
      { k: 'hrustemovic', n: 'Rad s Aminom Hrustemović (IMH)', tip: 'tekst' },
      { k: 'napredak', n: 'Napredak i preostale potrebe', tip: 'tekst' },
      { k: 'koraci', n: 'Naredni koraci', tip: 'tekst' }
    ]},
    { kod: 'G', naziv: 'Radionice i profesionalni razvoj', polja: [
      { k: 'plan', n: 'Planirane i održane radionice', tip: 'tekst' },
      { k: 'evaluacija', n: 'Evaluacija i primjena', tip: 'tekst' }
    ]},
    { kod: 'H', naziv: 'Razvoj potencijala', polja: [
      { k: 'pregled', n: 'Pregled procesa (bez kvota i etiketiranja)', tip: 'tekst' },
      { k: 'planovi', n: 'Planovi obogaćivanja i praćenje', tip: 'tekst' }
    ]},
    { kod: 'I', naziv: 'Tranzicije', polja: [
      { k: 'imh', n: 'IMH → IDSS predškolska grupa', tip: 'tekst' },
      { k: 'prvi', n: 'Predškolska → I razred', tip: 'tekst' },
      { k: 'deveti', n: 'IX razred → srednja škola', tip: 'tekst' }
    ]},
    { kod: 'K', naziv: 'Rizici', polja: [
      { k: 'pregled', n: 'Pregled rizika i postupanje (hitno se ne čeka mjesec)', tip: 'tekst' }
    ]},
    { kod: 'L', naziv: 'Roditelji i prevencija', polja: [
      { k: 'konsultacije', n: 'Konsultacije i radionice (agregirano)', tip: 'tekst' },
      { k: 'prevencija', n: 'Preventivni rad (agregirano)', tip: 'tekst' }
    ]},
    { kod: 'M', naziv: 'Preporuke i mjere', polja: [
      { k: 'nove', n: 'Nove mjere u mjesecu', tip: 'tekst' },
      { k: 'u_toku', n: 'Mjere u toku / kojima ističe rok', tip: 'tekst' },
      { k: 'zatvorene', n: 'Zatvorene mjere i dokaz učinka', tip: 'tekst' }
    ]},
    { kod: 'N', naziv: 'Završna procjena', polja: [
      { k: 'opca_procjena', n: 'Opća procjena mjeseca', tip: 'tekst', obavezno: true },
      { k: 'realizacija_plana', n: 'Realizacija plana', tip: 'tekst' },
      { k: 'odstupanja', n: 'Ključna odstupanja', tip: 'tekst' },
      { k: 'odluke', n: 'Odluke potrebne od uprave', tip: 'tekst' },
      { k: 'fokus_narednog', n: 'Fokus narednog mjeseca', tip: 'tekst', obavezno: true }
    ]}
  ];

  /* Polja harmonizacijskog analitičkog reda (mandat §5.3.E) */
  const HARMONIZACIJA_POLJA = ['c_injenica', 'znacenje', 'potreba', 'mjera', 'odgovornost', 'rok', 'provjera'];
  const HARMONIZACIJA_NAZIVI = { c_injenica: 'Činjenica', znacenje: 'Značenje', potreba: 'Potreba', mjera: 'Mjera', odgovornost: 'Odgovornost', rok: 'Rok', provjera: 'Provjera' };

  /* ---------- Datum i radni dani (prikaz; server je autoritet) ---------- */
  function noviDatum(d) { return d instanceof Date ? new Date(d) : new Date(d + 'T00:00:00'); }
  // lokalni kalendarski dan (ranije toISOString: u Sarajevu, UTC+1/+2, ponoć je davala prethodni dan — 05.12.2026.)
  function iso(d) { return d.getFullYear() + '-' + String(d.getMonth() + 1).padStart(2, '0') + '-' + String(d.getDate()).padStart(2, '0'); }
  function danOdmora(d) { const x = noviDatum(d); const dow = x.getDay(); return dow === 0 || dow === 6; }
  function jeNeradni(d, neradni) { const x = iso(noviDatum(d)); return (neradni || []).some(n => n.datum === x); }
  function prviRadni(poslije, neradni) {
    let d = noviDatum(poslije); d.setDate(d.getDate() + 1);
    while (danOdmora(d) || jeNeradni(d, neradni)) d.setDate(d.getDate() + 1);
    return d;
  }
  function rokPodnosenja(godina, mjesec, dan, neradni) {
    dan = dan || 5;
    let d = new Date(godina, mjesec - 1 + 1, dan);
    while (danOdmora(d) || jeNeradni(d, neradni)) d.setDate(d.getDate() + 1);
    return iso(d);
  }
  function danaDo(datumRoka) {
    if (!datumRoka) return null;
    const r = noviDatum(datumRoka); const n = new Date(); n.setHours(0,0,0,0);
    return Math.round((r - n) / 86400000);
  }
  function prikazDatum(d) { if (!d) return ''; const x = noviDatum(d); return x.toLocaleDateString('bs-BA', { day: '2-digit', month: '2-digit', year: 'numeric' }); }

  /* ---------- KPI pragovi (prikaz; server računa obračun) ---------- */
  function statusProcenta(p, pragZeleno, pragZuto) {
    if (p === null || p === undefined) return { c: 'sivo', t: 'Nije dostupno' };
    pragZeleno = pragZeleno || 80; pragZuto = pragZuto || 50;
    if (p >= pragZeleno) return { c: 'zeleno', t: 'Zeleno' };
    if (p >= pragZuto) return { c: 'zuto', t: 'Žuto' };
    return { c: 'crveno', t: 'Crveno' };
  }
  function znakTekst(z) { return { OK: '', 'N/A': 'N/A', MISSING_DATA: 'Nije uneseno' }[z] || z; }

  /* ---------- Klijentska validacija predaje (server validira opet) ---------- */
  function nedostajuObavezna(sadrzaj) {
    const f = [];
    // Ista pravila kao server (lider.idss_pv_validiraj, revizija 05.12.2026.): obavezna polja obrasca B, E i N.
    const tekst = (c, k) => String((sadrzaj && sadrzaj[c] && sadrzaj[c][k]) || '').trim();
    if (!tekst('B', 'postignuca')) f.push('B: Najvažnija realizovana postignuća');
    if (!tekst('B', 'prioriteti')) f.push('B: Prioriteti za naredni mjesec');
    const redovi = sadrzaj && Array.isArray(sadrzaj.E) ? sadrzaj.E : [];
    if (!redovi.some(r => r && typeof r === 'object' && Object.values(r).some(v => String(v ?? '').trim())))
      f.push('E: Harmonizacija (najmanje jedan popunjen analitički red)');
    if (!tekst('N', 'opca_procjena')) f.push('N: Opća procjena');
    if (!tekst('N', 'fokus_narednog')) f.push('N: Fokus narednog mjeseca');
    return f;
  }

  return {
    ULOGE, USTANOVE, USTANOVAX, STATUS_IZV, STATUS_PREP, KATEGORIJA_RIZIKA, OSOBE, TRANZICIJE,
    VRSTE_AKTIVNOSTI, MJESECI, SEKCIJE, HARMONIZACIJA_POLJA, HARMONIZACIJA_NAZIVI,
    noviDatum, iso, danOdmora, jeNeradni, prviRadni, rokPodnosenja, danaDo, prikazDatum,
    statusProcenta, znakTekst, nedostajuObavezna
  };
})();
