"""Tüm anahtar kelimeleri iki sitede tarar, filtreler ve veritabanına yazar."""
import json
import threading
import time
from pathlib import Path

from . import db
from .kaynaklar import KAYNAKLAR, EngelHatasi, oturum_ac

AYAR_YOLU = Path(__file__).resolve().parent.parent / "ayarlar.json"

_kilit = threading.Lock()
durum = {"calisiyor": False, "mesaj": "", "baslangic": None}


def ayar_oku() -> dict:
    return json.loads(AYAR_YOLU.read_text(encoding="utf-8"))


def _kucuk(s: str) -> str:
    return (s or "").replace("I", "ı").replace("İ", "i").lower()


def _uygun(ilan: dict, ayar: dict) -> bool:
    baslik = _kucuk(ilan["baslik"])
    if not baslik or any(_kucuk(h) in baslik for h in ayar.get("haric_kelimeler", [])):
        return False
    sehirler = [_kucuk(s) for s in ayar.get("sehirler", [])]
    if sehirler and not any(s in _kucuk(ilan.get("konum")) for s in sehirler):
        return False
    return True


def tara(kaydet_log=print) -> tuple[int, int, str | None]:
    """(yeni, toplam, hata) döner. Aynı anda tek tarama çalışır."""
    if not _kilit.acquire(blocking=False):
        return 0, 0, "Zaten bir tarama sürüyor"
    durum.update(calisiyor=True, baslangic=time.time(), mesaj="Başlıyor")
    ayar = ayar_oku()
    oturum = oturum_ac()
    toplanan: dict[str, dict] = {}
    hatalar = []
    try:
        for kaynak, fonk in KAYNAKLAR.items():
            for anahtar in ayar["anahtar_kelimeler"]:
                durum["mesaj"] = f"{kaynak}: {anahtar}"
                try:
                    for ilan in fonk(oturum, anahtar, ayar):
                        if _uygun(ilan, ayar):
                            toplanan.setdefault(ilan["id"], ilan)
                except EngelHatasi as e:
                    hatalar.append(str(e))
                    kaydet_log(f"! {e} — {kaynak} bu tur atlandı")
                    break
                except Exception as e:  # ağ hatası vb.: bu kelimeyi geç
                    hatalar.append(f"{kaynak}/{anahtar}: {e}")
                    kaydet_log(f"! {kaynak}/{anahtar}: {e}")
        yeni = db.kaydet(list(toplanan.values()))
        hata = "; ".join(hatalar)[:500] or None
        db.tarama_kaydet(yeni, len(toplanan), hata)
        kaydet_log(f"Tarama bitti: {len(toplanan)} ilan, {yeni} yeni")
        return yeni, len(toplanan), hata
    finally:
        durum.update(calisiyor=False, mesaj="")
        _kilit.release()


def arka_planda_tara() -> bool:
    if durum["calisiyor"]:
        return False
    threading.Thread(target=tara, daemon=True).start()
    return True


def zamanlayici_baslat() -> None:
    """Panel açıkken her N saatte bir tarar; son tarama eskiyse hemen başlar."""
    def dongu():
        while True:
            saat = ayar_oku().get("otomatik_tarama_saat") or 0
            if saat <= 0:
                return
            son = db.son_tarama()
            gecen = time.time() - (son["zaman"] if son else 0)
            if gecen >= saat * 3600:
                tara()
                continue
            time.sleep(min(saat * 3600 - gecen, 600))
    threading.Thread(target=dongu, daemon=True).start()
