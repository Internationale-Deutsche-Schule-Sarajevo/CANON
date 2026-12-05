/* =====================================================================
   ŠKOLSKI KALENDAR — zajednički ekran za Pedagog, Psiholog i Pedagoško vodstvo
   (odluka direktora 05.12.2026.: „Novi ekran 'Školski kalendar'“).
   Izvorna datoteka: kalendar/kalendar_skola.js; u svaku aplikaciju se kopira kao src/kalendar_skola.js
   (kalendar/provjeri_kopije.py provjerava da su kopije iste).
   * Prikazuje sve datume iz odgovora servera ({ok, danas, stavke}); server odlučuje koje ustanove korisnik vidi.
   * Tekst se uvijek upisuje kao textContent (nikad kao HTML).
   * Samo prikaz: rokove računa server; neradni dani (praznici) pomjeraju rokove, raspusti ne.
   ===================================================================== */
const SkolskiKalendar = (() => {
  'use strict';
  const VRSTE = {
    NERADNI: { t: 'Praznik (neradni dan)', k: 'sk-neradni' },
    RASPUST: { t: 'Raspust', k: 'sk-raspust' },
    NENASTAVNI: { t: 'Bez nastave, osoblje radi', k: 'sk-nenastavni' },
    DOGADJAJ: { t: 'Događaj', k: 'sk-dogadjaj' },
    PROJEKT: { t: 'Projekt', k: 'sk-projekt' },
    VAZAN_DATUM: { t: 'Važan datum', k: 'sk-vazno' }
  };
  const USTANOVE = { IDSS: 'IDSS osnovna škola', IDSS_PREDSKOLSKA: 'IDSS predškolska grupa', IMH: 'Vrtić IMH' };
  const MJESECI = ['januar', 'februar', 'mart', 'april', 'maj', 'juni', 'juli', 'august', 'septembar', 'oktobar', 'novembar', 'decembar'];
  const DANI = ['ned', 'pon', 'uto', 'sri', 'čet', 'pet', 'sub'];

  function n(oznaka, klasa, tekst, ...djeca) {
    const e = document.createElement(oznaka);
    if (klasa) e.className = klasa;
    if (tekst != null) e.textContent = String(tekst);
    for (const d of djeca) if (d) e.appendChild(d);
    return e;
  }
  const uDatum = iso => { const [g, m, d] = String(iso).split('-').map(Number); return new Date(Date.UTC(g, m - 1, d)); };
  const prikaz = iso => { const d = uDatum(iso); return `${DANI[d.getUTCDay()]} ${d.getUTCDate()}. ${d.getUTCMonth() + 1}. ${d.getUTCFullYear()}.`; };
  const brojDana = s => Math.round((uDatum(s.do) - uDatum(s.od)) / 86400000) + 1;
  function raspon(s) {
    if (s.od === s.do) return prikaz(s.od);
    return `${prikaz(s.od)} – ${prikaz(s.do)} (${brojDana(s)} dana)`;
  }
  const kljucMjeseca = iso => String(iso).slice(0, 7);
  const nazivMjeseca = k => { const [g, m] = k.split('-').map(Number); return `${MJESECI[m - 1]} ${g}.`; };

  /* Datumi neradnih dana (GGGG-MM-DD) iz odgovora: za prikaz rokova u kalendaru aplikacije. */
  function neradniDani(stavke) {
    const izlaz = new Set();
    for (const s of stavke || []) {
      if (s.vrsta !== 'NERADNI') continue;
      for (let d = uDatum(s.od); d <= uDatum(s.do); d = new Date(d.getTime() + 86400000)) izlaz.add(d.toISOString().slice(0, 10));
    }
    return [...izlaz].sort();
  }
  /* Stavke koje obuhvataju dati dan (GGGG-MM-DD). */
  const naDan = (stavke, iso) => (stavke || []).filter(s => s.od <= iso && iso <= s.do);

  function oznaka(vrsta) {
    const v = VRSTE[vrsta] || { t: vrsta, k: 'sk-vazno' };
    return n('span', 'sk-oznaka ' + v.k, v.t);
  }

  /* Glavni prikaz. `glavni` je prazan kontejner ekrana; `r` je odgovor RPC funkcije kalendara. */
  function prikazi(glavni, r) {
    const stavke = (r && r.stavke) || [];
    const danas = (r && r.danas) || new Date().toISOString().slice(0, 10);
    const ustanove = [...new Set(stavke.map(s => s.ustanova))];
    const godine = [...new Set(stavke.map(s => s.skolska_godina))].filter(Boolean);
    const filtar = { ustanova: 'SVE', vrsta: 'SVE', prosli: false };

    const izborUstanove = n('select', 'sk-izbor');
    izborUstanove.setAttribute('aria-label', 'Ustanova');
    izborUstanove.appendChild(Object.assign(n('option', null, 'Sve ustanove'), { value: 'SVE' }));
    for (const u of ['IDSS', 'IDSS_PREDSKOLSKA', 'IMH']) if (ustanove.includes(u)) izborUstanove.appendChild(Object.assign(n('option', null, USTANOVE[u]), { value: u }));
    const izborVrste = n('select', 'sk-izbor');
    izborVrste.setAttribute('aria-label', 'Vrsta datuma');
    izborVrste.appendChild(Object.assign(n('option', null, 'Sve vrste'), { value: 'SVE' }));
    for (const [k, v] of Object.entries(VRSTE)) if (stavke.some(s => s.vrsta === k)) izborVrste.appendChild(Object.assign(n('option', null, v.t), { value: k }));
    const prosli = Object.assign(n('input'), { type: 'checkbox', id: 'sk-prosli' });
    const prosliOznaka = n('label', 'sk-kvacica', null, prosli, document.createTextNode(' Prikaži i prošle datume'));
    prosliOznaka.setAttribute('for', 'sk-prosli');

    const sadrzaj = n('div', 'sk-sadrzaj');
    sadrzaj.setAttribute('aria-live', 'polite');

    function vidljive() {
      return stavke.filter(s => (filtar.ustanova === 'SVE' || s.ustanova === filtar.ustanova)
        && (filtar.vrsta === 'SVE' || s.vrsta === filtar.vrsta));
    }
    function red(s) {
      const tr = n('tr', s.do < danas ? 'sk-proslo' : (s.od <= danas ? 'sk-danas' : ''));
      tr.appendChild(n('td', 'sk-datum', raspon(s)));
      tr.appendChild(n('td', null, USTANOVE[s.ustanova] || s.ustanova));
      tr.appendChild(n('td', null, null, oznaka(s.vrsta)));
      tr.appendChild(n('td', null, s.naziv));
      return tr;
    }
    function tabela(lista) {
      const t = n('table', 'sk-tabela');
      const zag = n('tr');
      for (const z of ['Datum', 'Ustanova', 'Vrsta', 'Naziv']) zag.appendChild(n('th', null, z));
      t.appendChild(n('thead', null, null, zag));
      const tijelo = n('tbody');
      for (const s of lista) tijelo.appendChild(red(s));
      t.appendChild(tijelo);
      return n('div', 'sk-omot-tabele', null, t);
    }
    function osvjezi() {
      sadrzaj.replaceChildren();
      const lista = vidljive();
      const uskoro = lista.filter(s => s.do >= danas).slice(0, 6);
      const panelUskoro = n('section', 'sk-panel', null, n('h2', null, 'Uskoro'));
      panelUskoro.appendChild(uskoro.length ? tabela(uskoro) : n('p', 'sk-prazno', 'Nema predstojećih datuma za odabrani prikaz.'));
      sadrzaj.appendChild(panelUskoro);
      const poMjesecima = new Map();
      for (const s of lista) {
        if (!filtar.prosli && s.do < danas) continue;
        const k = kljucMjeseca(s.od);
        if (!poMjesecima.has(k)) poMjesecima.set(k, []);
        poMjesecima.get(k).push(s);
      }
      if (!poMjesecima.size) sadrzaj.appendChild(n('p', 'sk-prazno', 'Nema datuma za odabrani prikaz.'));
      for (const [k, l] of poMjesecima) {
        const p = n('section', 'sk-panel', null, n('h2', null, nazivMjeseca(k)));
        p.appendChild(tabela(l));
        sadrzaj.appendChild(p);
      }
    }
    izborUstanove.addEventListener('change', () => { filtar.ustanova = izborUstanove.value; osvjezi(); });
    izborVrste.addEventListener('change', () => { filtar.vrsta = izborVrste.value; osvjezi(); });
    prosli.addEventListener('change', () => { filtar.prosli = prosli.checked; osvjezi(); });

    const legenda = n('ul', 'sk-legenda');
    for (const k of Object.keys(VRSTE)) legenda.appendChild(n('li', null, null, oznaka(k)));
    glavni.replaceChildren(
      n('div', 'sk-zaglavlje', null,
        n('h1', null, 'Školski kalendar' + (godine.length ? ' ' + godine.join(', ') : '')),
        n('div', 'sk-filteri', null, izborUstanove, izborVrste, prosliOznaka)),
      n('p', 'sk-napomena', 'Službeni kalendar škole. Praznici (neradni dani) pomjeraju rokove predaje i dopune izvještaja; '
        + 'raspusti i dani bez nastave ne pomjeraju rokove, jer osoblje tada radi.'),
      legenda,
      stavke.length ? sadrzaj : n('p', 'sk-prazno', 'Školski kalendar još nije unesen.'));
    if (stavke.length) osvjezi();
  }

  return { prikazi, neradniDani, naDan, VRSTE, USTANOVE, prikaz, raspon };
})();
if (typeof module !== 'undefined') module.exports = SkolskiKalendar;
