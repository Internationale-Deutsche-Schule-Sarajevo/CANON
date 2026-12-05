/* =====================================================================
   UI OSNOVA — prijava, okvir, navigacija, početna, kalendar, arhiva, admin.
   ===================================================================== */
const UI = (() => {
  'use strict';
  const app = () => document.getElementById('aplikacija');
  const stanje = {
    profil: null, postavke: {}, kpiDef: [],
    godina: null, mjesec: null,
    kabinet: null,         // aktivni ekran
    pocetnaCache: null
  };

  /* ---------- pomoćne funkcije prikaza ---------- */
  function el(oznaka, atributi, ...djeca) {
    const e = document.createElement(oznaka);
    for (const [k, v] of Object.entries(atributi || {})) {
      if (k === 'klasa') e.className = v;
      else if (k === 'tekst') e.textContent = v;
      else if (k.startsWith('on') && typeof v === 'function') e.addEventListener(k.slice(2), v);
      else e.setAttribute(k, v);
    }
    for (const d of djeca) if (d != null) e.appendChild(typeof d === 'string' ? document.createTextNode(d) : d);
    return e;
  }
  function cip(status, tekst) { return el('span', { klasa: 'cip ' + status, tekst }); }
  function poruka(kontejner, tip, tekst) {
    const p = el('div', { klasa: 'poruka ' + tip, role: 'alert', tekst });
    kontejner.prepend(p);
    setTimeout(() => p.remove(), 6000);
  }
  function trenutniPeriod() {
    const sada = new Date();
    stanje.godina = stanje.godina || sada.getFullYear();
    stanje.mjesec = stanje.mjesec || sada.getMonth() + 1;
  }
  function odabirPerioda(OnChange) {
    const g = el('select', { 'aria-label': 'Godina' }, ...[2025, 2026, 2027, 2028].map(y => el('option', { value: y, tekst: y })));
    const m = el('select', { 'aria-label': 'Mjesec' }, ...L.MJESECI.map((n, i) => el('option', { value: i + 1, tekst: n })));
    g.value = stanje.godina; m.value = stanje.mjesec;
    g.addEventListener('change', () => { stanje.godina = +g.value; OnChange(); });
    m.addEventListener('change', () => { stanje.mjesec = +m.value; OnChange(); });
    return el('div', { klasa: 'dugmad', style: 'align-items:center' }, g, m);
  }

  /* ---------- PRIJAVA ---------- */
  /* Revizija 05.12.2026.: prijava istog oblika i ponašanja kao u aplikacijama Pedagog i Psiholog
     (logo, naslov „IDSS …“, podnaslov, e-pošta i lozinka; trajna poruka o grešci; dugme se
     zaključava tokom prijave; prijava preživljava osvježavanje; avatar lidera Amine Rizvan Habul, bez dodatne kartice). */
  const NASLOV = 'IDSS Pedagoško vodstvo';
  function ekranPrijava(greska) {
    document.title = 'Prijava · ' + NASLOV;
    const email = el('input', { type: 'email', id: 'p-email', required: '', autocomplete: 'username' });
    const loz = el('input', { type: 'password', id: 'p-loz', required: '', autocomplete: 'current-password' });
    const porukaOkvir = el('div', { id: 'p-poruka', role: 'alert' });
    const greskaU = tekst => porukaOkvir.replaceChildren(el('div', { klasa: 'greska-okvir', tekst }));
    const dugme = el('button', { type: 'submit', klasa: 'dugme zlato', id: 'p-dugme', tekst: 'Prijavi se' });
    const forma = el('form', { onsubmit: async ev => {
        ev.preventDefault(); porukaOkvir.replaceChildren();
        if (!Api.konfigurisano()) { greskaU('Aplikacija nije podešena: nedostaje adresa projekta ili javni ključ.'); return; }
        dugme.disabled = true; dugme.textContent = 'Prijava…';
        const r = await Api.prijava(email.value.trim(), loz.value);
        dugme.disabled = false; dugme.textContent = 'Prijavi se';
        if (!r.ok) { greskaU(r.poruka); return; }
        pokreni();
      } },
      el('div', { klasa: 'polje' }, el('label', { for: 'p-email', tekst: 'E-pošta' }), email),
      el('div', { klasa: 'polje' }, el('label', { for: 'p-loz', tekst: 'Lozinka' }), loz),
      porukaOkvir, dugme);
    app().replaceChildren(el('div', { klasa: 'prijava-omot' }, el('main', { klasa: 'prijava' },
      el('img', { src: 'https://idss.edu.ba/wp-content/uploads/2024/03/logo_white.png', alt: 'IDSS', onerror: e => { e.target.style.display = 'none'; } }),
      el('h1', { tekst: NASLOV }),
      el('p', { klasa: 'podnaslov', style: 'margin-bottom:1rem', tekst: 'Mjesečni izvještaj pedagoškog vodstva za direktora škole' }),
      forma)));
    if (greska) greskaU(greska);
  }

  function nakonPrijave(profilOdgovor) {
    stanje.profil = profilOdgovor.profil;
    stanje.postavke = profilOdgovor.postavke || {};
    stanje.kpiDef = profilOdgovor.kpi_definicije || [];
    trenutniPeriod();
    idi(stanje.profil.uloga === 'admin' ? 'admin' : 'pocetna');   // D2: admin ima samo tehničke postavke
  }

  /* ---------- OKVIR + NAVIGACIJA ---------- */
  const NAVIGACIJA = [
    { kod: 'pocetna', t: 'Početna', uloge: ['lider', 'direktor'] },
    { kod: 'izvjestaj', t: 'Mjesečni izvještaj', uloge: ['lider', 'direktor'] },
    { kod: 'idss', t: 'IDSS', uloge: ['lider', 'direktor'] },
    { kod: 'imh', t: 'IMH', uloge: ['lider', 'direktor'] },
    { kod: 'harmonizacija', t: 'Ukupni status i harmonizacija', uloge: ['lider', 'direktor'] },
    { kod: 'mentorstvo', t: 'Mentorstvo', uloge: ['lider', 'direktor'] },
    { kod: 'radionice', t: 'Radionice i razvoj', uloge: ['lider', 'direktor'] },
    { kod: 'potencijali', t: 'Razvoj potencijala', uloge: ['lider', 'direktor'] },
    { kod: 'tranzicije', t: 'Tranzicije', uloge: ['lider', 'direktor'] },
    { kod: 'preporuke', t: 'Preporuke i mjere', uloge: ['lider', 'direktor'] },
    { kod: 'rizici', t: 'Rizici', uloge: ['lider', 'direktor'] },
    { kod: 'kalendar', t: 'Kalendar', uloge: ['lider', 'direktor'] },
    { kod: 'skolski', t: 'Školski kalendar', uloge: ['lider', 'direktor'] },
    { kod: 'arhiva', t: 'Arhiva izvještaja', uloge: ['lider', 'direktor'] },
    { kod: 'pregledi', t: 'Pregledi 30/90/180', uloge: ['lider', 'direktor'] },
    { kod: 'admin', t: 'Administracija', uloge: ['admin', 'lider', 'direktor'] }
  ];   // direktor (direktor@idss.ba) vidi sve ekrane i ima sva prava (odluka 05.12.2026., 006); zasebna uloga admin: samo administracija (D2)
  function okvir() {
    const nav = el('nav', { klasa: 'nav', 'aria-label': 'Glavna navigacija' },
      el('div', { klasa: 'nav-u' },
        ...NAVIGACIJA.filter(n => n.uloge.includes(stanje.profil.uloga)).map(n =>
          el('a', { href: '#', tekst: n.t, onclick: ev => { ev.preventDefault(); idi(n.kod); }, 'aria-current': stanje.kabinet === n.kod ? 'page' : null }))));
    app().replaceChildren(
      el('header', { klasa: 'traka' },
        el('div', { klasa: 'traka-u' },
          el('div', { klasa: 'marka' },
            el('img', { src: 'https://idss.edu.ba/wp-content/uploads/2024/03/logo_white.png', alt: 'IDSS', onerror: e => { e.target.style.display = 'none'; } }),
            el('div', { klasa: 'tekst' }, 'Pedagoško vodstvo', el('small', { tekst: 'IDSS · IMH — Amina Rizvan Habul' }))),
          el('div', { klasa: 'razmak' }),
          el('div', { klasa: 'korisnik' },
            el('b', { tekst: stanje.profil.ime || '' }),
            el('span', { klasa: 'uloga', tekst: stanje.profil.uloga })),
          el('button', { klasa: 'dugme-traka', tekst: 'Štampa', onclick: () => window.print() }),
          el('button', { klasa: 'dugme-traka', tekst: 'Odjava', onclick: () => { Api.odjava(); ekranPrijava(); } }))),
      nav,
      el('main', { id: 'glavni' })
    );
  }
  function idi(kabinet) {
    // ekran koji uloga ne smije vidjeti (npr. admin, odluka D2) vodi na zadani ekran uloge
    if (!NAVIGACIJA.some(n => n.kod === kabinet && n.uloge.includes(stanje.profil.uloga))) kabinet = stanje.profil.uloga === 'admin' ? 'admin' : 'pocetna';
    stanje.kabinet = kabinet;
    const stavka = NAVIGACIJA.find(n => n.kod === kabinet);
    document.title = (stavka ? stavka.t : 'Početna') + ' · ' + NASLOV;
    okvir();
    const glavni = document.getElementById('glavni');
    const ekrani = { pocetna: ekranPocetna, izvjestaj: UI.ekranIzvjestaj, idss: Moduli.ekranUstanova('IDSS'), imh: Moduli.ekranUstanova('IMH'),
      harmonizacija: Moduli.ekranHarmonizacija, mentorstvo: Moduli.ekranMentorstvo, radionice: Moduli.ekranRadionice,
      potencijali: Moduli.ekranPotencijali, tranzicije: Moduli.ekranTranzicije, preporuke: Moduli.ekranPreporuke,
      rizici: Moduli.ekranRizici, kalendar: ekranKalendar, skolski: ekranSkolskiKalendar, arhiva: ekranArhiva, pregledi: Moduli.ekranPregledi, admin: ekranAdmin };
    Promise.resolve(ekrani[kabinet](glavni)).catch(g => {
      if (g && g.kod === 'SESIJA_ISTEKLA') { Api.odjava(); ekranPrijava(g.poruka); return; }
      glavni.replaceChildren(el('div', { klasa: 'poruka greska', tekst: (g && g.poruka) || 'Došlo je do greške pri učitavanju ekrana.' })); });
  }

  /* ---------- POČETNA ---------- */
  async function ekranPocetna(glavni) {
    trenutniPeriod();
    const r = await Api.pocetna(stanje.godina, stanje.mjesec);
    if (!r.ok) throw r;
    const d = r.podaci;
    const statusIzv = d.izvjestaj ? L.STATUS_IZV[d.izvjestaj.status] : null;
    const dana = L.danaDo(d.rok_podnosenja);   // revizija 05.12.2026. (PV-09): ranije ReferenceError, početna se nije prikazivala
    const kpi = d.kpi || { stavke: [], ukupno: null, kritican_propust: false, prag_zeleno: 80, prag_zuto: 50 };
    const sp = L.statusProcenta(kpi.ukupno, kpi.prag_zeleno, kpi.prag_zuto);

    const kpiKartice = el('div', { klasa: 'mreza dva' },
      el('div', { klasa: 'kpi-kartica' },
        el('div', { klasa: 'podnaslov', tekst: 'Ukupna realizacija (primjenjivi KPI-jevi)' }),
        el('div', { klasa: 'v', tekst: kpi.ukupno === null || kpi.ukupno === undefined ? 'Nije dostupno' : kpi.ukupno + ' %' }),
        el('div', {}, cip(sp.c, sp.t)),
        kpi.kritican_propust ? el('div', { klasa: 'upozorenje', tekst: 'SAFETY & COMPLIANCE OVERRIDE: postoji kritičan propust (zaštita djece / sigurnost / usklađenost). Ukupni procenat ga ne može kompenzirati — odmah postupiti i eskalirati.' }) : null
      ),
      el('div', { klasa: 'kpi-kartica' },
        el('div', { klasa: 'podnaslov', tekst: 'Aktivnosti — planirano / realizovano' }),
        el('div', { klasa: 'v', tekst: `${d.aktivnosti.IDSS_real + d.aktivnosti.IMH_real + d.aktivnosti.ZAJEDNICKO_real}` }),
        el('div', { klasa: 'podnaslov', tekst: `IDSS: ${d.aktivnosti.IDSS_real} real. / ${d.aktivnosti.IDSS_plan} plan. · IMH: ${d.aktivnosti.IMH_real} real. / ${d.aktivnosti.IMH_plan} plan.` })
      )
    );

    const kpiTabela = el('table', { klasa: 'tabela' },
      el('thead', {}, el('tr', {}, el('th', { tekst: 'KPI' }), el('th', { tekst: 'Ustanova' }), el('th', { tekst: 'Vrijednost' }), el('th', { tekst: 'Ostvarenje' }), el('th', { tekst: 'Status' }))),
      el('tbody', {}, ...kpi.stavke.map(s => {
        const st = L.statusProcenta(s.procent, kpi.prag_zeleno, kpi.prag_zuto);
        const def = stanje.kpiDef.find(x => x.kod === s.kod && x.ustanova === s.ustanova);
        return el('tr', {},
          el('td', { tekst: (def && def.naziv) || s.kod }),
          el('td', { tekst: L.USTANOVAX[s.ustanova] || s.ustanova }),
          el('td', { tekst: s.znak !== 'OK' ? L.znakTekst(s.znak) : (s.stvarno ?? '') }),
          el('td', { klasa: 'ucinak', tekst: s.procent === null ? '—' : Math.round(s.procent) + ' %' }),
          el('td', {}, cip(st.c, st.t)));
      }))
    );

    const upozorenja = el('div');
    if (d.rizici.zastita > 0) upozorenja.append(el('div', { klasa: 'upozorenje', tekst: `Zaštita djeteta / zakonska usklađenost: ${d.rizici.zastita} otvorenih. Postupa se ODMAH prema važećem protokolu — ne čeka se mjesečni izvještaj.` }));
    if (d.rizici.hitno > 0) upozorenja.append(el('div', { klasa: 'upozorenje', tekst: `Hitnih rizika: ${d.rizici.hitno}. Neposredno postupanje i obavještavanje nadležnih osoba.` }));
    if (dana !== null && dana <= 5 && (!d.izvjestaj || ['nacrt', 'vracen'].includes(d.izvjestaj.status)))
      upozorenja.append(el('div', { klasa: 'upozorenje zuto', tekst: `Rok predaje mjesečnog izvještaja: ${L.prikazDatum(d.rok_podnosenja)} (za ${dana} dana).` }));

    glavni.replaceChildren(
      el('div', { klasa: 'zaglavlje' },
        el('h1', { tekst: `Početna — ${L.MJESECI[stanje.mjesec - 1]} ${stanje.godina}` }),
        odabirPerioda(() => idi('pocetna'))
      ),
      upozorenja,
      el('div', { klasa: 'panel' },
        el('h2', { tekst: 'Mjesečni izvještaj' }),
        d.izvjestaj
          ? el('div', {}, el('p', {}, 'Status: ', cip(statusIzv.c, statusIzv.t), d.izvjestaj.na_vrijeme === false ? el('span', { tekst: ' · predano POSLIJE roka' }) : null),
              d.izvjestaj.direktor_napomena ? el('p', { tekst: 'Napomena direktora: ' + d.izvjestaj.direktor_napomena }) : null,
              el('div', { klasa: 'dugmad' }, el('button', { klasa: 'dugme sporedno', tekst: 'Otvori izvještaj', onclick: () => idi('izvjestaj') })))
          : el('div', {}, el('p', { tekst: 'Izvještaj za period još nije kreiran.' }),
              el('div', { klasa: 'dugmad' }, el('button', { klasa: 'dugme', tekst: 'Kreiraj izvještaj', onclick: () => idi('izvjestaj') })))
      ),
      kpiKartice,
      el('div', { klasa: 'panel' }, el('h2', { tekst: 'KPI sažetak' }), kpiTabela),
      el('div', { klasa: 'mreza dva' },
        el('div', { klasa: 'panel' }, el('h2', { tekst: 'Preporuke i mjere' }),
          el('ul', {},
            el('li', { tekst: `Otvorene: ${d.preporuke.otvorene}` }),
            el('li', { tekst: `Čekaju odluku uprave: ${d.preporuke.ceka_odluku}` }),
            el('li', { tekst: `Istekao rok (nezatvorene): ${d.preporuke.istekao_rok}` })),
          el('div', { klasa: 'dugmad' }, el('button', { klasa: 'mali-dugme', tekst: 'Otvori registar', onclick: () => idi('preporuke') }))),
        el('div', { klasa: 'panel' }, el('h2', { tekst: 'Rizici' }),
          el('ul', {},
            el('li', { tekst: `Hitno: ${d.rizici.hitno}` }),
            el('li', { tekst: `Zaštita djeteta: ${d.rizici.zastita}` }),
            el('li', { tekst: `Prioritetno: ${d.rizici.prioritetno}` })),
          el('div', { klasa: 'dugmad' }, el('button', { klasa: 'mali-dugme', tekst: 'Otvori registar', onclick: () => idi('rizici') })))
      ),
      el('div', { klasa: 'panel' }, el('h2', { tekst: 'Formalni pregledi mandata' }),
        d.pregledi && d.pregledi.length
          ? el('ul', {}, ...d.pregledi.map(p => el('li', { tekst: `${p.vrsta}: ${L.prikazDatum(p.datum)}` })))
          : el('p', { klasa: 'prazno', tekst: 'Pregledi 30/90/180 dana još nisu zavedeni.' }),
        el('div', { klasa: 'dugmad' }, el('button', { klasa: 'mali-dugme', tekst: 'Pregledi', onclick: () => idi('pregledi') })))
    );
  }

  /* ---------- KALENDAR ---------- */
  async function ekranKalendar(glavni) {
    trenutniPeriod();
    const [akt, sesije, rad, prep, skola] = await Promise.all([
      Api.izvjestaj(stanje.godina, stanje.mjesec),
      Api.registar('mentorske_sesije'),
      Api.registar('radionice'),
      Api.registar('preporuke'),
      Api.skolskiKalendar()
    ]);
    const skolske = skola.ok ? skola.stavke : [];
    const aktivnosti = (akt.ok ? akt.aktivnosti : []);
    const g = stanje.godina, m = stanje.mjesec;
    const prvi = new Date(g, m - 1, 1);
    const pocetak = new Date(prvi); pocetak.setDate(1 - ((prvi.getDay() + 6) % 7));
    const neradni = SkolskiKalendar.neradniDani(skolske).map(datum => ({ datum }));   // 008: rok se prikazuje kao na serveru (praznici pomjeraju rok)
    // rok koji pada u prikazanom mjesecu: izvještaj za prethodni mjesec (ranije se računao rok za izvještaj ovog mjeseca,
    // koji pada u sljedećem mjesecu, pa se oznaka roka nikad nije vidjela — 05.12.2026.)
    const pg = m === 1 ? g - 1 : g, pm = m === 1 ? 12 : m - 1;
    const rok = L.rokPodnosenja(pg, pm, stanje.postavke.rok_dan_sljedeceg_mjeseca || 5, neradni);
    const dani = [];
    for (let i = 0; i < 42; i++) { const d = new Date(pocetak); d.setDate(pocetak.getDate() + i); dani.push(d); }
    const celije = dani.map(d => {
      const di = L.iso(d);
      const uMjesecu = d.getMonth() === m - 1;
      if (!uMjesecu) return el('div', { klasa: 'kal-dan', style: 'opacity:.35' }, el('div', { klasa: 'n', tekst: d.getDate() }));
      const stavke = [];
      for (const a of aktivnosti) if (a.datum && L.iso(L.noviDatum(a.datum)) === di)
        stavke.push(el('div', { klasa: 'stavka ' + (a.planirano ? 'plan' : 'real'), tekst: (a.planirano ? 'Plan: ' : '') + a.naslov }));
      for (const s of (sesije.podaci || [])) if (s.datum && L.iso(L.noviDatum(s.datum)) === di)
        stavke.push(el('div', { klasa: 'stavka plan', tekst: 'Mentorstvo: ' + (L.OSOBE[s.osoba] || {}).t }));
      for (const rr of (rad.podaci || [])) if (rr.datum && L.iso(L.noviDatum(rr.datum)) === di)
        stavke.push(el('div', { klasa: 'stavka real', tekst: 'Radionica: ' + rr.tema }));
      for (const p of (prep.podaci || [])) if (p.rok && L.iso(L.noviDatum(p.rok)) === di)
        stavke.push(el('div', { klasa: 'stavka rok', tekst: 'Rok preporuke: ' + p.oblast }));
      if (di === rok) stavke.push(el('div', { klasa: 'stavka rok', tekst: `ROK: izvještaj za ${L.MJESECI[pm - 1].toLowerCase()}` }));
      for (const s of SkolskiKalendar.naDan(skolske, di))
        stavke.push(el('div', { klasa: 'stavka skola ' + (SkolskiKalendar.VRSTE[s.vrsta] || {}).k, tekst: `${s.naziv} (${s.ustanova === 'IMH' ? 'IMH' : s.ustanova === 'IDSS' ? 'IDSS' : 'IDSS predšk.'})` }));
      return el('div', { klasa: 'kal-dan' + (L.danOdmora(d) ? ' vikend' : '') },
        el('div', { klasa: 'n', tekst: d.getDate() }), ...stavke);
    });
    glavni.replaceChildren(
      el('div', { klasa: 'zaglavlje' }, el('h1', { tekst: `Kalendar — ${L.MJESECI[m - 1]} ${g}` }), odabirPerioda(() => idi('kalendar'))),
      el('div', { klasa: 'panel' },
        el('div', { klasa: 'kal-mreza', role: 'grid' },
          ...['Pon', 'Uto', 'Sri', 'Čet', 'Pet', 'Sub', 'Ned'].map(n => el('div', { klasa: 'podnaslov', tekst: n })),
          ...celije))
    );
  }

  /* ---------- ŠKOLSKI KALENDAR (008: IDSS, IDSS predškolska grupa i vrtić IMH) ---------- */
  async function ekranSkolskiKalendar(glavni) {
    const r = await Api.skolskiKalendar();
    if (!r.ok) throw r;
    SkolskiKalendar.prikazi(glavni, r);
  }

  /* ---------- ARHIVA ---------- */
  async function ekranArhiva(glavni) {
    const g = stanje.godina;
    const mjeseci = [];
    for (let m = 12; m >= 1; m--) {
      const r = await Api.pocetna(g, m);
      if (r.ok && r.podaci.izvjestaj) mjeseci.push({ m, p: r.podaci });
    }
    const redovi = mjeseci.map(x => {
      const s = L.STATUS_IZV[x.p.izvjestaj.status];
      const kpi = x.p.kpi || {};
      const sp = L.statusProcenta(kpi.ukupno, kpi.prag_zeleno, kpi.prag_zuto);
      return el('tr', {},
        el('td', { tekst: `${L.MJESECI[x.m - 1]} ${g}` }),
        el('td', {}, cip(s.c, s.t)),
        el('td', { tekst: kpi.ukupno === null || kpi.ukupno === undefined ? 'Nije dostupno' : kpi.ukupno + ' %' }),
        el('td', {}, cip(sp.c, sp.t)),
        el('td', { tekst: (kpi.kritican_propust ? 'KRITIČAN PROPUST' : '—') }),
        el('td', {}, el('button', { klasa: 'mali-dugme', tekst: 'Otvori', onclick: () => { stanje.mjesec = x.m; idi('izvjestaj'); } })));
    });
    glavni.replaceChildren(
      el('div', { klasa: 'zaglavlje' }, el('h1', { tekst: 'Arhiva izvještaja — ' + g }),
        el('select', { 'aria-label': 'Godina', onchange: ev => { stanje.godina = +ev.target.value; idi('arhiva'); } },
          ...[2025, 2026, 2027, 2028].map(y => el('option', { value: y, tekst: y })))),
      el('div', { klasa: 'panel' },
        mjeseci.length
          ? el('table', { klasa: 'tabela' },
              el('thead', {}, el('tr', {}, el('th', { tekst: 'Period' }), el('th', { tekst: 'Status' }), el('th', { tekst: 'Ukupna realizacija' }), el('th', { tekst: 'Prag' }), el('th', { tekst: 'Override' }), el('th', { tekst: '' }))),
              el('tbody', {}, ...redovi))
          : el('p', { klasa: 'prazno', tekst: 'Nema predatih izvještaja za odabranu godinu.' }))
    );
  }

  /* ---------- ADMINISTRACIJA ---------- */
  async function ekranAdmin(glavni) {
    const uloga = stanje.profil.uloga;
    const info = el('div', { klasa: 'panel' }, el('h2', { tekst: 'Konfiguracija (samo za admina — u produkciji preko SQL-a)' }),
      el('p', { klasa: 'podnaslov', tekst: `rok_dan_sljedeceg_mjeseca = ${stanje.postavke.rok_dan_sljedeceg_mjeseca || 5} · rok_dopune_radnih_dana = ${stanje.postavke.rok_dopune_radnih_dana || 3} · pragovi = ${stanje.postavke.prag_zeleno || 80}/${stanje.postavke.prag_zuto || 50}` }),
      el('p', { klasa: 'podnaslov', tekst: 'Postavke, profili i neradni dani mijenjaju se u Supabase SQL Editoru (lider.postavke, lider.profili, lider.neradni_dani). Sve izmjene idu u revizorski trag.' }));
    glavni.replaceChildren(
      el('div', { klasa: 'zaglavlje' }, el('h1', { tekst: 'Administracija' }),
        el('span', { klasa: 'cip sivo', tekst: 'Uloga: ' + uloga })),
      info,
      ['admin', 'direktor'].includes(uloga) ? null : el('div', { klasa: 'upozorenje zuto', tekst: 'Administracijske funkcije dostupne su samo ovlaštenom administratoru.' })
    );
  }

  /* ---------- start ---------- */
  // Kao Pedagog i Psiholog: postojeća prijava se provjerava („Provjera prijave…“) i preživljava
  // osvježavanje stranice; račun bez profila dobija ekran „Pristup nije moguć“ s povratkom na prijavu.
  async function pokreni() {
    if (!Api.konfigurisano()) { ekranPrijava(); return; }
    app().replaceChildren(el('div', { klasa: 'ucitava', role: 'status' }, el('div', {}, el('div', { klasa: 'vrti', 'aria-hidden': 'true' }), 'Provjera prijave…')));
    if (!(await Api.obnovi())) { ekranPrijava(); return; }
    const p = await Api.profil();
    if (p.kod === 'SESIJA_ISTEKLA') { Api.odjava(); ekranPrijava(p.poruka); return; }
    if (!p.ok) {
      document.title = 'Prijava · ' + NASLOV;
      app().replaceChildren(el('div', { klasa: 'prijava-omot' }, el('main', { klasa: 'prijava' },
        el('h1', { tekst: 'Pristup nije moguć' }),
        el('div', { klasa: 'greska-okvir', role: 'alert', tekst: p.poruka }),
        p.kod === 'NEOVLASTEN' ? el('p', { tekst: 'Obratite se upravi škole da Vam otvori pristup.' }) : null,
        el('button', { type: 'button', klasa: 'dugme sekund', tekst: 'Nazad na prijavu', onclick: () => { Api.odjava(); ekranPrijava(); } }))));
      return;
    }
    nakonPrijave(p);
  }

  return { pokreni, idi, ekranPrijava, stanje, el, cip, poruka, odabirPerioda, trenutniPeriod };
})();
