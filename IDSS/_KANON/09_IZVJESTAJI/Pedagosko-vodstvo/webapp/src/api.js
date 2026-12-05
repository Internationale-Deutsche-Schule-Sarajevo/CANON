/* =====================================================================
   API — jedini sloj koji komunicira sa serverom.
   * Supabase: Auth REST (/auth/v1) + PostgREST RPC (/rest/v1/rpc/idss_pv_*).
     Ishod operacije je UVIJEK u tijelu odgovora ({ok, kod, poruka}), ne u HTTP statusu.
   * Postavke veze dolaze isključivo iz ugrađene konfiguracije (window.IDSS_CONFIG, build.py).
   Sve odluke o ulozi i pravima donosi server; klijent ih samo prikazuje.
   Revizija 05.12.2026. (PV-04, PV-05): sesija kao u aplikacijama Pedagog i Psiholog
   (prekid mreže pri osvježavanju prijave ne odjavljuje korisnika; bez sesije nema poziva
   s javnim ključem); uklonjeni demo režim i lokalna postavka veze.
   ===================================================================== */
const Api = (() => {
  'use strict';
  const MREZA = { ok: false, kod: 'MREZA', poruka: 'Nema veze sa serverom. Provjerite internet i pokušajte ponovo.', mreza: true };
  const ISTEKLO = { ok: false, kod: 'SESIJA_ISTEKLA', poruka: 'Sesija je istekla. Prijavite se ponovo.' };
  const KLJUC_SESIJE = 'pv_sesija';
  let cfg = { url: '', kljuc: '' };
  try { if (window.IDSS_CONFIG) { postavi(window.IDSS_CONFIG); } } catch (e) {}
  let sesija = null;                // { access, refresh, istice }
  const SS = (() => { try { return window.sessionStorage; } catch (e) { return null; } })();
  const ssSet = (k, v) => { try { SS && (v === null ? SS.removeItem(k) : SS.setItem(k, v)); } catch (e) { /* privatni prozor */ } };

  function postavi(c) { cfg = { url: String(c.url || '').replace(/\/+$/, ''), kljuc: c.kljuc || '' }; }
  const konfigurisano = () => /^https:\/\/[a-z0-9-]+\.supabase\.co$/i.test(cfg.url) && cfg.kljuc.length > 20;

  async function http(putanja, opcije, bezAuth) {
    const ctl = new AbortController(); const t = setTimeout(() => ctl.abort(), 25000);
    try {
      const h = { apikey: cfg.kljuc, 'Content-Type': 'application/json' };
      h.Authorization = 'Bearer ' + ((!bezAuth && sesija) ? sesija.access : cfg.kljuc);
      const r = await fetch(cfg.url + putanja, { ...opcije, headers: { ...h, ...(opcije.headers || {}) }, signal: ctl.signal });
      let tijelo = null; try { tijelo = await r.json(); } catch (e) { /* prazno */ }
      return { status: r.status, tijelo };
    } catch (e) { return null; } finally { clearTimeout(t); }
  }
  /* true = obnovljeno; false = server odbija (prijava je stvarno istekla); null = nema mreže */
  async function obnoviToken() {
    if (!sesija || !sesija.refresh) return false;
    const r = await http('/auth/v1/token?grant_type=refresh_token', { method: 'POST', body: JSON.stringify({ refresh_token: sesija.refresh }) }, true);
    if (!r) return null;   // nema mreže: sesiju ne brisati, osvježavanje se ponavlja pri sljedećem pozivu
    if (r.status === 200 && r.tijelo && r.tijelo.access_token) { spremiSesiju(r.tijelo); return true; }
    return false;
  }
  function spremiSesiju(t) {
    sesija = { access: t.access_token, refresh: t.refresh_token, istice: Date.now() + (t.expires_in || 3600) * 1000 };
    ssSet(KLJUC_SESIJE, JSON.stringify(sesija));
  }
  function obrisiSesiju() { sesija = null; ssSet(KLJUC_SESIJE, null); }

  // N-3 (05.12.2026.): znak NUL (npr. iz teksta zalijepljenog iz PDF-a) baza ne prima; uklanja se iz svih tekstova prije slanja.
  const bezNul = (k, v) => typeof v === 'string' ? v.replace(/\u0000/g, '') : v;
  async function rpc(ime, args, drugiPut) {
    if (!sesija) return ISTEKLO;   // bez sesije se poziv ne šalje s javnim ključem
    if (sesija.istice - Date.now() < 30000 && !drugiPut) {
      const o = await obnoviToken();
      if (o === null) return MREZA;
      if (!o) { obrisiSesiju(); return ISTEKLO; }
    }
    const r = await http('/rest/v1/rpc/' + ime, { method: 'POST', body: JSON.stringify(args || {}, bezNul) });
    if (!r) return MREZA;
    if (r.status === 401 || (r.tijelo && (r.tijelo.code === 'PGRST301' || /JWT/i.test(r.tijelo.message || '')))) {
      if (!drugiPut) {
        const o = await obnoviToken();
        if (o) return rpc(ime, args, true);
        if (o === null) return MREZA;
      }
      obrisiSesiju(); return ISTEKLO;
    }
    if (r.status === 404 || (r.tijelo && r.tijelo.code === 'PGRST202'))
      return { ok: false, kod: 'NIJE_POSTAVLJENO', poruka: 'Baza nije pripremljena: pokrenite SQL datoteke iz mape „supabase“ u Supabase SQL Editoru.' };
    if (r.status === 403 || (r.tijelo && r.tijelo.code === '42501'))
      return { ok: false, kod: 'NEOVLASTEN', poruka: 'Pristup nije dozvoljen.' };
    if (r.status >= 500 || !r.tijelo || typeof r.tijelo.ok !== 'boolean')
      return { ok: false, kod: 'GRESKA_SERVERA', poruka: 'Došlo je do greške na serveru. Pokušajte ponovo.' };
    return r.tijelo;
  }

  return {
    konfigurisano,
    /* Prijava preživljava osvježavanje stranice (kao Pedagog i Psiholog): sesija iz sessionStorage. */
    async obnovi() {
      let s = null; try { s = SS && SS.getItem(KLJUC_SESIJE); } catch (e) { s = null; }
      if (!s) return false;
      try { sesija = JSON.parse(s); } catch (e) { sesija = null; return false; }
      if (!sesija || !sesija.access) { sesija = null; return false; }
      if (sesija.istice < Date.now() + 5000) return obnoviToken();
      return true;
    },
    async prijava(email, lozinka) {
      if (!konfigurisano()) return { ok: false, kod: 'KONFIG', poruka: 'Aplikacija nije podešena: nedostaje adresa projekta ili javni ključ.' };
      const r = await http('/auth/v1/token?grant_type=password', { method: 'POST', body: JSON.stringify({ email, password: lozinka }) }, true);
      if (!r) return MREZA;
      if (r.status === 400 && r.tijelo && /invalid/i.test(r.tijelo.error_description || r.tijelo.msg || ''))
        return { ok: false, kod: 'PRIJAVA', poruka: 'Neispravna e-pošta ili lozinka.' };
      if (r.status !== 200 || !r.tijelo || !r.tijelo.access_token)
        return { ok: false, kod: 'PRIJAVA', poruka: (r.tijelo && (r.tijelo.error_description || r.tijelo.msg)) || 'Prijava nije uspjela.' };
      spremiSesiju(r.tijelo);
      return { ok: true };
    },
    async profil() { return rpc('idss_pv_profil'); },
    async pocetna(g, m) { return rpc('idss_pv_pocetna', { p_godina: g, p_mjesec: m }); },
    async izvjestaj(g, m) { return rpc('idss_pv_izvjestaj', { p_godina: g, p_mjesec: m }); },
    async spremiNacrt(g, m, sadrzaj, revizija, zahtjev) { return rpc('idss_pv_spremi_nacrt', { p_godina: g, p_mjesec: m, p_sadrzaj: sadrzaj, p_revizija: revizija, p_zahtjev: zahtjev }); },
    async podnesi(g, m, revizija, zahtjev) { return rpc('idss_pv_podnesi', { p_godina: g, p_mjesec: m, p_revizija: revizija, p_zahtjev: zahtjev }); },
    async vrati(g, m, napomena) { return rpc('idss_pv_vrati', { p_godina: g, p_mjesec: m, p_napomena: napomena }); },
    async odobri(g, m, ocjena) { return rpc('idss_pv_odobri', { p_godina: g, p_mjesec: m, p_ocjena: ocjena }); },
    async zakljucaj(g, m) { return rpc('idss_pv_zakljucaj', { p_godina: g, p_mjesec: m }); },
    async registar(tabela, g, m) { return rpc('idss_pv_registar', { p_tabela: tabela, p_godina: g ?? null, p_mjesec: m ?? null }); },
    async registarUpis(tabela, podatak) { return rpc('idss_pv_registar_upis', { p_tabela: tabela, p_podatak: podatak }); },
    async registarBrisi(tabela, id, razlog) { return rpc('idss_pv_registar_brisi', { p_tabela: tabela, p_id: id, p_razlog: razlog }); },
    async skolskiKalendar() { return rpc('idss_pv_kalendar'); },   // školski kalendar IDSS, predškolske grupe i IMH (008)
    odjava() { obrisiSesiju(); }
  };
})();
