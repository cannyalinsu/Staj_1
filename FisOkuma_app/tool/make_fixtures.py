"""Mizan cihaz testi için sahte fiş ve fatura görselleri üretir ve integration_test/fixtures.g.dart'a gömer.

Kullanım: python tool/make_fixtures.py <geçici klasör>
Gerekenler: Pillow, qrcode (pip install pillow qrcode), Windows Consolas/Arial yazı tipleri.
"""
import base64
import json
import random
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

import qrcode  # noqa: E402

OUT = Path(sys.argv[1])
OUT.mkdir(parents=True, exist_ok=True)
MONO = ImageFont.truetype('C:/Windows/Fonts/consola.ttf', 30)
MONO_B = ImageFont.truetype('C:/Windows/Fonts/consolab.ttf', 34)
SANS = ImageFont.truetype('C:/Windows/Fonts/arial.ttf', 26)


def vkn(nine: str) -> str:
    for last in range(10):
        s = nine + str(last)
        d = [int(c) for c in s]
        total = 0
        for i in range(9):
            t = (d[i] + 10 - (i + 1)) % 10
            if t != 0:
                t = (t * pow(2, 10 - (i + 1))) % 9
                t = 9 if t == 0 else t
            total += t
        if (10 - total % 10) % 10 == d[9]:
            return s
    raise ValueError(nine)


def receipt(name, lines, tilt=0.0, noise=False):
    w, h = 760, 60 + 44 * len(lines)
    img = Image.new('RGB', (w, h), 'white')
    d = ImageDraw.Draw(img)
    y = 30
    for text, align, bold in lines:
        f = MONO_B if bold else MONO
        tw = d.textlength(text, font=f)
        x = (w - tw) / 2 if align == 'c' else (w - 30 - tw if align == 'r' else 30)
        d.text((x, y), text, fill='black', font=f)
        y += 44
    if noise:
        bg = Image.new('RGB', (w + 160, h + 160), (205, 200, 190))
        bg.paste(img, (80, 80))
        img = bg.rotate(tilt, resample=Image.BICUBIC, expand=True, fillcolor=(205, 200, 190))
        px = img.load()
        rnd = random.Random(3)
        for _ in range(img.width * img.height // 60):
            x, yy = rnd.randrange(img.width), rnd.randrange(img.height)
            px[x, yy] = (120, 120, 120)
        img = img.filter(ImageFilter.GaussianBlur(0.6))
    img.convert('L').save(OUT / name, quality=80)


def row(left, right):
    return (f'{left:<20}{right:>16}', 'l', False)


def invoice(name, data, title):
    img = Image.new('RGB', (1240, 1754), 'white')
    d = ImageDraw.Draw(img)
    d.text((80, 80), title, fill='black', font=ImageFont.truetype('C:/Windows/Fonts/arialbd.ttf', 44))
    y = 170
    for k in ['vkntckn', 'avkntckn', 'no', 'tarih', 'odenecek']:
        d.text((80, y), f'{k}: {data[k]}', fill='black', font=SANS)
        y += 40
    q = qrcode.QRCode(border=4, box_size=8, error_correction=qrcode.constants.ERROR_CORRECT_M)
    q.add_data(json.dumps(data, ensure_ascii=False))
    q.make(fit=True)
    qr = q.make_image(fill_color='black', back_color='white').convert('RGB')
    img.paste(qr, (img.width - qr.width - 60, 420))  # sayfanın içinde, yazıların altında
    img.convert('L').save(OUT / name, quality=85)


petrol, lokanta, eczane, kirt = vkn('681045329'), vkn('301228754'), vkn('550731906'), vkn('412095387')
cases = []

receipt('r1_akaryakit.jpg', [
    ('ÖZTÜRK PETROL LTD.ŞTİ.', 'c', True), ('ESENYURT V.D. ' + petrol, 'c', False),
    ('TARİH:05/12/2026  SAAT:08:41', 'l', False), ('FİŞ NO:0187', 'l', False),
    row('MOTORİN %20', '*2.169,15'), row('TOPKDV', '*361,53'), row('TOPLAM', '*2.169,15'),
    row('NAKİT', '*2.200,00'), ('Z NO:0456', 'l', False)])
cases.append({'file': 'r1_akaryakit.jpg', 'taxId': petrol, 'date': '2026-12-05', 'total': 2169.15, 'rates': [20], 'payment': 'cash', 'category': 'fuel'})

receipt('r2_lokanta.jpg', [
    ('LEZZET SOFRASI LOKANTASI', 'c', True), ('KADIKÖY V.D. ' + lokanta, 'c', False),
    ('TARİH:03.12.2026  SAAT:13:05', 'l', False), ('FİŞ NO:0021', 'l', False),
    row('ADANA KEBAP %10', '*450,00'), row('AYRAN %10', '*60,00'), row('TOPKDV', '*46,36'),
    row('TOPLAM', '*510,00'), ('KREDİ KARTI', 'l', False)])
cases.append({'file': 'r2_lokanta.jpg', 'taxId': lokanta, 'date': '2026-12-03', 'total': 510.0, 'rates': [10], 'payment': 'card', 'category': 'food'})

receipt('r3_eczane.jpg', [
    ('DENİZ ECZANESİ', 'c', True), ('VKN ' + eczane, 'c', False),
    ('TARİH:01.12.2026', 'l', False), ('FİŞ NO:0099', 'l', False),
    row('İLAÇ %10', '*320,00'), row('VİTAMİN %20', '*150,00'), row('KOLONYA %20', '*55,00'),
    row('TOPKDV', '*63,26'), row('TOPLAM', '*525,00'), ('BANKA KARTI', 'l', False)])
cases.append({'file': 'r3_eczane.jpg', 'taxId': eczane, 'date': '2026-12-01', 'total': 525.0, 'rates': [10, 20], 'payment': 'card'})

receipt('r4_kirtasiye_egik.jpg', [
    ('ÖZGÜR KIRTASİYE', 'c', True), (kirt, 'c', False),
    ('TARİH:02.12.2026', 'l', False), ('FİŞ NO:0310', 'l', False),
    row('A4 KAĞIT %20', '*240,00'), row('KALEM %20', '*60,00'), row('TOPKDV', '*50,00'),
    row('TOPLAM', '*300,00'), ('KART', 'l', False)], tilt=3.0, noise=True)
cases.append({'file': 'r4_kirtasiye_egik.jpg', 'taxId': kirt, 'date': '2026-12-02', 'total': 300.0, 'rates': [20], 'payment': 'card', 'category': 'office'})

invoice('q1_efatura.jpg', {
    'vkntckn': petrol, 'avkntckn': '4829157365', 'senaryo': 'TEMELFATURA', 'tip': 'SATIS', 'tarih': '2026-11-30',
    'no': 'ABC2026000000123', 'ettn': '7f1c2d3e-0000-4000-8000-000000000001', 'parabirimi': 'TRY',
    'kdvmatrah(1)': '1000.00', 'hesaplanankdv(1)': '10.00', 'kdvmatrah(10)': '500.00', 'hesaplanankdv(10)': '50.00',
    'kdvmatrah(20)': '2000.00', 'hesaplanankdv(20)': '400.00', 'vergidahil': '3960.00', 'odenecek': '3960.00'}, 'e-FATURA')
cases.append({'file': 'q1_efatura.jpg', 'taxId': petrol, 'date': '2026-11-30', 'total': 3960.0, 'rates': [1, 10, 20], 'type': 'eInvoice', 'number': 'ABC2026000000123'})

invoice('q2_earsiv.jpg', {
    'vkntckn': eczane, 'avkntckn': '10000000146', 'senaryo': 'EARSIVFATURA', 'tip': 'SATIS', 'tarih': '2026-12-02',
    'no': 'GIB2026000000777', 'ettn': '0b6e7a10-1111-4222-8333-444455556666', 'parabirimi': 'TRY',
    'kdvmatrah(20)': '100.00', 'hesaplanankdv(20)': '20.00', 'vergidahil': '120.00', 'odenecek': '120.00'}, 'e-ARŞİV FATURA')
cases.append({'file': 'q2_earsiv.jpg', 'taxId': eczane, 'date': '2026-12-02', 'total': 120.0, 'rates': [20], 'type': 'eArchive', 'number': 'GIB2026000000777'})

dart = Path(__file__).resolve().parent.parent / 'integration_test' / 'fixtures.g.dart'
body = ['// Üretildi: tool/make_fixtures.py. Elle değiştirme.', '// ignore_for_file: lines_longer_than_80_chars', '',
        "const fixtureCases = r'''" + json.dumps(cases, ensure_ascii=False) + "''';", '', 'const fixtureImages = <String, String>{']
for c in cases:
    body.append(f"  '{c['file']}': '{base64.b64encode((OUT / c['file']).read_bytes()).decode()}',")
body.append('};')
dart.write_text('\n'.join(body) + '\n', encoding='utf-8')
print(len(cases), 'görsel', dart, dart.stat().st_size // 1024, 'KB')
