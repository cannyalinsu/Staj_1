"""Fiş/fatura okuma veri seti (test_data/receipts).

Görseller internetten (Wikimedia Commons ve CORD) alınır, lisansları manifest.json'da yazılıdır.
Görseller ve OCR çıktısı git dışındadır; manifest.json (kaynak, lisans, yazar, beklenen değerler) git'tedir.

Adımlar (FisOkuma_app klasöründe, Pillow gerekir):
  python tool/receipts_dataset.py download        # manifest'teki görselleri indirir
  python tool/receipts_dataset.py embed           # integration_test/dataset.g.dart üretir
  flutter test integration_test/dataset_ocr_test.dart -d <cihaz> > ocr.log
  python tool/receipts_dataset.py collect ocr.log # test_data/receipts/ocr.json
  flutter test test/dataset_test.dart             # ölçüm
"""
import base64
import io
import json
import pathlib
import sys
import time
import urllib.error
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
DIR = ROOT / 'test_data' / 'receipts'
UA = {'User-Agent': 'mizan-receipt-dataset/1.0'}


def get(url):
    for k in range(6):
        try:
            return urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=90).read()
        except urllib.error.HTTPError as e:
            if e.code != 429:
                raise
            time.sleep(30 * (k + 1))  # Commons istek sınırı
    raise SystemExit(f'indirilemedi: {url}')


def manifest():
    return json.loads((DIR / 'manifest.json').read_text(encoding='utf-8'))


def download():
    for m in manifest():
        path = DIR / m['file']
        if path.exists():
            continue
        if m['source'] == 'cord':
            rows = json.loads(get('https://datasets-server.huggingface.co/rows?dataset=naver-clova-ix/cord-v2'
                                  f"&config=default&split=test&offset={m['cord_row']}&length=1"))
            data = get(rows['rows'][0]['row']['image']['src'])
        else:
            data = get(m['image'])
            time.sleep(5)
        if 'crop' in m:  # tek görseldeki birden çok fişten biri
            from PIL import Image
            im = Image.open(io.BytesIO(data)).convert('RGB')
            x0, y0, x1, y1 = m['crop']
            buf = io.BytesIO()
            im.crop((round(x0 * im.width), round(y0 * im.height), round(x1 * im.width), round(y1 * im.height))).save(buf, 'JPEG', quality=92)
            data = buf.getvalue()
        path.write_bytes(data)
        print('indirildi', m['file'])


def embed():
    from PIL import Image
    lines = ['// Üretilen dosya (git dışı): python tool/receipts_dataset.py embed. Lisanslar: test_data/receipts/manifest.json',
             'const datasetImages = <String, String>{']
    for m in manifest():
        im = Image.open(DIR / m['file']).convert('RGB')
        if im.width > 1200:
            im = im.resize((1200, round(im.height * 1200 / im.width)), Image.LANCZOS)
        buf = io.BytesIO()
        im.save(buf, 'JPEG', quality=85)
        lines.append(f"  '{m['file']}': '{base64.b64encode(buf.getvalue()).decode()}',")
    lines.append('};')
    (ROOT / 'integration_test' / 'dataset.g.dart').write_text('\n'.join(lines) + '\n', encoding='utf-8')
    print('yazıldı: integration_test/dataset.g.dart')


def collect(log):
    parts = {}
    for line in pathlib.Path(log).read_text(encoding='utf-8', errors='replace').splitlines():
        i = line.find('DS|')
        if i < 0:
            continue
        _, file, k, n, chunk = line[i:].strip().split('|', 4)
        parts.setdefault(file, [None] * int(n))[int(k)] = chunk
    out = []
    for file, chunks in parts.items():
        if None in chunks:
            raise SystemExit(f'eksik parça: {file}')
        out.append(json.loads(base64.b64decode(''.join(chunks)).decode('utf-8')))
    (DIR / 'ocr.json').write_text(json.dumps(out, ensure_ascii=False, indent=1), encoding='utf-8')
    print(len(out), 'görsel: test_data/receipts/ocr.json')


if __name__ == '__main__':
    cmd = sys.argv[1] if len(sys.argv) > 1 else ''
    if cmd == 'download':
        download()
    elif cmd == 'embed':
        embed()
    elif cmd == 'collect' and len(sys.argv) > 2:
        collect(sys.argv[2])
    else:
        print(__doc__)
