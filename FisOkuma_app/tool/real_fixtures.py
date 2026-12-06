"""Gerçek fiş fotoğraflarını Wikimedia Commons'tan indirip integration_test/real.g.dart'a gömer.

Görseller CC BY-SA 4.0 lisanslı; depoya konmaz (real.g.dart git dışında).
  - Media Markt Türkiye faturası 2018, yazar: Satirdan kahraman
  - Samsunspor otopark fişi, yazar: Cobija
Kaynak: https://commons.wikimedia.org/wiki/Category:Receipts_of_Turkey
Gerekenler: Pillow. Çalıştırma: python tool/real_fixtures.py
"""
import base64
import io
import pathlib
import urllib.request

from PIL import Image

FILES = {
    'mediamarkt.jpg': ('https://upload.wikimedia.org/wikipedia/commons/0/01/Media_Markt_T%C3%BCrkiye_faturas%C4%B1_2018.jpg', 1400),
    'otopark.jpg': ('https://upload.wikimedia.org/wikipedia/commons/8/8b/Samsunspor_otopark_alan%C4%B1_fi%C5%9F.jpg', 1000),
}

out = pathlib.Path(__file__).resolve().parent.parent / 'integration_test' / 'real.g.dart'
lines = ['// Üretilen dosya (git dışı): python tool/real_fixtures.py. Wikimedia Commons, CC BY-SA 4.0.',
         'const realImages = <String, String>{']
for name, (url, width) in FILES.items():
    req = urllib.request.Request(url, headers={'User-Agent': 'mizan-test-fixtures/1.0'})
    im = Image.open(io.BytesIO(urllib.request.urlopen(req, timeout=60).read())).convert('RGB')
    if im.width > width:
        im = im.resize((width, round(im.height * width / im.width)), Image.LANCZOS)
    buf = io.BytesIO()
    im.save(buf, 'JPEG', quality=88)
    lines.append(f"  '{name}': '{base64.b64encode(buf.getvalue()).decode()}',")
    print(name, im.size)
lines.append('};')
out.write_text('\n'.join(lines) + '\n', encoding='utf-8')
print('yazıldı:', out)
