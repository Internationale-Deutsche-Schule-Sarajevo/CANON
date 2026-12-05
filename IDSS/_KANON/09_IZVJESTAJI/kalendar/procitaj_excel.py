"""Čita školski kalendar (Excel: listovi IDSS, IDSS_Preschool, IMH) i piše kalendar_<godina>.json.

Upotreba:  python procitaj_excel.py <putanja do .xlsx> [izlaz.json]      (treba paket openpyxl)
Zatim:     python generisi_sql.py <kalendar.json>                       (piše SQL za sve tri aplikacije)

Pravila (odluka direktora, 05.12.2026.):
  * kategorija dana = boja ćelije s brojem dana, prema legendi lista (redovi 36–40);
  * NERADNI = zeleni „Non-working days“ + praznici iz legende koji padaju u raspust (Božić, Nova godina);
    „Staff Training“ nije neradni dan za osoblje (vrsta NENASTAVNI);
  * oznaka preko spojenih ćelija vrijedi za sve obuhvaćene dane;
  * raspust = uzastopni dani obojeni kao „Holidays“ ili obuhvaćeni oznakom „… Holidays“;
  * događaj bez boje (npr. vikend) prepoznaje se po nazivu iz legende „Events“.
"""
import datetime
import json
import sys

import openpyxl
from openpyxl.utils import range_boundaries

MJ = ['September', 'October', 'November', 'December', 'January', 'February', 'March', 'April', 'May', 'June', 'July', 'August']
WD = ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su']
USTANOVA = {'IDSS': 'IDSS', 'IDSS_Preschool': 'IDSS_PREDSKOLSKA', 'IMH': 'IMH'}
PREVOD = {
    "Statehood Day BH": "Dan državnosti BiH", "Catholic Christmas Day": "Božić (katolički)", "New Year's Day": "Nova godina",
    "Orthodox Christmas Day": "Božić (pravoslavni)", "Independence Day BH": "Dan nezavisnosti BiH", "Eid al-Fitr": "Ramazanski bajram",
    "Catholic Easter": "Uskrs (katolički)", "Orthodox Easter": "Uskrs (pravoslavni)", "Labor Day": "Praznik rada", "Eid al-Adha": "Kurban-bajram",
    "Parents Evening": "Roditeljski sastanak", "German Unity Day": "Dan njemačkog jedinstva", "Halloween": "Halloween",
    "Laternenfest": "Laternenfest (povorka lampiona)", "Thanksgiving Day": "Dan zahvalnosti", "Winter Celebration": "Zimska priredba",
    "Winter Celebration / Toddlers": "Zimska priredba (jaslička grupa)", "Winter Celebration / Preschoolers": "Zimska priredba (predškolci)",
    "Carnival": "Karneval", "Open Day": "Dan otvorenih vrata", "Reading Day": "Dan čitanja", "Sports Day": "Sportski dan",
    "Summerfest": "Ljetni festival (Summerfest)", "Project Week": "Projektna sedmica", "Summer School": "Ljetna škola",
    "Preparation Week": "Sedmica pripreme za školsku godinu", "Preparation week": "Sedmica pripreme za školsku godinu",
    "First Day of School": "Prvi dan škole", "World Teachers’ Day": "Svjetski dan učitelja",
    "Last Day of First Semester": "Posljednji dan prvog polugodišta", "First Day of Second Semester": "Prvi dan drugog polugodišta",
    "Women's Day": "Dan žena", "Mother's Day": "Majčin dan", "Last Day of School": "Posljednji dan škole",
    "Staff Training": "Stručno usavršavanje osoblja (bez djece)",
}
PRAZNICI_U_RASPUSTU = {"Catholic Christmas Day", "New Year's Day", "Orthodox Christmas Day"}


def boja(c):
    f = c.fill
    if not f or not f.fill_type:
        return None
    k = f.fgColor
    return ('rgb', k.rgb) if k.type == 'rgb' else ('theme', k.theme, round(k.tint or 0, 3))


def procitaj(putanja):
    wb = openpyxl.load_workbook(putanja)
    sve, napomene = [], []
    for ws in wb.worksheets:
        if ws.title not in USTANOVA:
            continue
        ust = USTANOVA[ws.title]
        legenda = {boja(ws.cell(r, 1)): ws.cell(r, 1).value for r in range(36, 41) if ws.cell(r, 1).value}
        legenda_tekst = {ws.cell(r, 1).value: (ws.cell(r, 4).value or '') for r in range(36, 41)}
        spojeno = {}
        for m in ws.merged_cells.ranges:
            c1, r1, c2, r2 = range_boundaries(m.coord)
            spojeno[(r1, c1)] = r2
        stavke, raspust = [], set()
        for c in range(1, ws.max_column + 1):
            mj = ws.cell(3, c).value
            if mj not in MJ:
                continue
            i = MJ.index(mj)
            god, mon = (2026 if i < 4 else 2027), (i + 8) % 12 + 1

            def dat(r):
                return datetime.date(god, mon, ws.cell(r, c).value)

            for r in range(4, 35):
                if not isinstance(ws.cell(r, c).value, int):
                    continue
                d = dat(r)
                if WD[d.weekday()] != ws.cell(r, c + 1).value:
                    napomene.append(f'{ws.title}: {d} je {WD[d.weekday()]}, a u tabeli piše „{ws.cell(r, c + 1).value}“')
                if legenda.get(boja(ws.cell(r, c))) == 'Holidays':
                    raspust.add(d)
            for r in range(4, 35):
                oznaka = ws.cell(r, c + 2).value
                if not oznaka or not str(oznaka).strip():
                    continue
                od, do = dat(r), dat(min(spojeno.get((r, c + 2), r), 34))
                kat = legenda.get(boja(ws.cell(r, c)))
                tekst = str(oznaka).replace('\n', ' ').strip()
                dijelovi = ['Orthodox Easter', 'Labor Day'] if 'Orthodox' in tekst and 'Labor' in tekst else [tekst]
                for dio in dijelovi:
                    if dio.endswith('Holidays'):
                        d = od
                        while d <= do:
                            raspust.add(d)
                            d += datetime.timedelta(1)
                        continue
                    if dio == 'Staff Training' or 'Preparation' in dio:
                        vrsta = 'NENASTAVNI'
                    elif kat == 'Non-working days' or (dio in PRAZNICI_U_RASPUSTU and dio in legenda_tekst.get('Non-working days', '')):
                        vrsta = 'NERADNI'
                    elif kat == 'Events' or dio.split(' / ')[0] in legenda_tekst.get('Events', ''):
                        vrsta = 'DOGADJAJ'
                    elif kat == 'Projects' or dio in ('Summer School', 'Project Week'):
                        vrsta = 'PROJEKT'
                    else:
                        vrsta = 'VAZAN_DATUM'
                    if dio not in PREVOD:
                        napomene.append(f'{ws.title}: naziv bez prevoda „{dio}“')
                    stavke.append(dict(ustanova=ust, od=od.isoformat(), do=do.isoformat(), vrsta=vrsta, naziv=PREVOD.get(dio, dio), izvor=dio))
        grupe = []
        for d in sorted(raspust):
            if grupe and (d - grupe[-1][1]).days == 1:
                grupe[-1][1] = d
            else:
                grupe.append([d, d])
        for a, b in grupe:
            n = ('Jesenji raspust' if a.month in (9, 10, 11) else 'Zimski raspust' if a.month in (12, 1, 2)
                 else 'Proljetni raspust' if a.month in (3, 4, 5) else 'Ljetni raspust')
            stavke.append(dict(ustanova=ust, od=a.isoformat(), do=b.isoformat(), vrsta='RASPUST', naziv=n, izvor='Holidays'))
        sve += sorted(stavke, key=lambda x: (x['od'], x['vrsta'], x['naziv']))
    return sve, napomene


if __name__ == '__main__':
    stavke, napomene = procitaj(sys.argv[1])
    izlaz = sys.argv[2] if len(sys.argv) > 2 else 'kalendar_2026_2027.json'
    with open(izlaz, 'w', encoding='utf-8', newline='\n') as h:
        json.dump(dict(skolska_godina='2026/2027', izvor=sys.argv[1].replace('\\', '/').split('/')[-1],
                       stavke=stavke, napomene_o_izvoru=napomene), h, ensure_ascii=False, indent=1)
        h.write('\n')
    for s in stavke:
        print(s['ustanova'].ljust(17), s['od'], (s['do'] if s['do'] != s['od'] else '').ljust(10), s['vrsta'].ljust(11), s['naziv'])
    print('Stavki:', len(stavke), '| Napomene o izvoru:', napomene)
