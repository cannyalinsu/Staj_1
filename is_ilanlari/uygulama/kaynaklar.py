"""LinkedIn (herkese açık ilan API'si) ve Kariyer.net arama sayfası okuyucuları."""
import datetime as dt
import random
import re
import time
from urllib.parse import urlencode

from bs4 import BeautifulSoup
from curl_cffi import requests


class EngelHatasi(Exception):
    """Site istekleri sınırladı (429/403)."""


def oturum_ac():
    return requests.Session(impersonate="chrome")


def _bekle(ayar):
    time.sleep(ayar["istek_arasi_saniye"] * random.uniform(0.8, 1.4))


def _getir(oturum, url: str, site: str):
    """429/403 gelirse artan sürelerle bekleyip tekrar dener."""
    for bekleme in (20, 60, None):
        r = oturum.get(url, timeout=30)
        if r.status_code not in (429, 999, 403):
            return r
        if bekleme is None:
            raise EngelHatasi(f"{site} {r.status_code} (hız sınırı)")
        time.sleep(bekleme)


def _metin(el) -> str:
    return " ".join(el.get_text(" ").split()) if el else ""


# ---------------- LinkedIn ----------------

LI_API = "https://www.linkedin.com/jobs-guest/jobs/api/seeMoreJobPostings/search"


def linkedin(oturum, anahtar: str, ayar: dict) -> list[dict]:
    p = {"keywords": anahtar, "location": ayar["konum"]}
    if ayar.get("linkedin_son_gun"):
        p["f_TPR"] = f"r{int(ayar['linkedin_son_gun']) * 86400}"
    if ayar.get("linkedin_seviye"):
        p["f_E"] = ",".join(map(str, ayar["linkedin_seviye"]))
    if ayar.get("linkedin_calisma_modeli"):
        p["f_WT"] = ",".join(map(str, ayar["linkedin_calisma_modeli"]))

    sonuc = []
    for sayfa in range(ayar["sayfa_sayisi"] * 2):  # API sayfası 10 ilan
        p["start"] = sayfa * 10
        r = _getir(oturum, f"{LI_API}?{urlencode(p)}", "LinkedIn")
        if r.status_code != 200 or not r.text.strip():
            break
        kartlar = BeautifulSoup(r.text, "html.parser").select("[data-entity-urn]")
        if not kartlar:
            break
        for k in kartlar:
            jid = k["data-entity-urn"].rsplit(":", 1)[-1]
            zaman = k.select_one("time[datetime]")
            sonuc.append({
                "id": f"li-{jid}",
                "kaynak": "linkedin",
                "baslik": _metin(k.select_one(".base-search-card__title")),
                "sirket": _metin(k.select_one(".base-search-card__subtitle")),
                "konum": _metin(k.select_one(".job-search-card__location")),
                "calisma": "",
                "tarih": zaman["datetime"] if zaman else None,
                "url": f"https://www.linkedin.com/jobs/view/{jid}/",
                "anahtar": anahtar,
            })
        _bekle(ayar)
    return sonuc


# ---------------- Kariyer.net ----------------

KN = "https://www.kariyer.net"


def _goreli_tarih(s: str) -> str | None:
    """'Bugün', '3 saat', '2 gün', '1 hafta', '1 ay' -> ISO tarih."""
    s = (s or "").lower()
    bugun = dt.date.today()
    m = re.search(r"(\d+)\s*(dakika|saat|gün|hafta|ay)", s)
    if "bugün" in s or (m and m.group(2) in ("dakika", "saat")):
        return bugun.isoformat()
    if "dün" in s:
        return (bugun - dt.timedelta(days=1)).isoformat()
    if not m:
        return None
    n = int(m.group(1))
    gun = {"gün": 1, "hafta": 7, "ay": 30}[m.group(2)] * n
    return (bugun - dt.timedelta(days=gun)).isoformat()


def kariyer(oturum, anahtar: str, ayar: dict) -> list[dict]:
    sonuc = []
    for sayfa in range(1, ayar["sayfa_sayisi"] + 1):
        p = {"kw": anahtar}
        if sayfa > 1:
            p["cp"] = sayfa
        r = _getir(oturum, f"{KN}/is-ilanlari?{urlencode(p)}", "Kariyer.net")
        if r.status_code != 200:
            break
        kartlar = BeautifulSoup(r.text, "html.parser").select('[data-test="ad-card"]')
        if not kartlar:
            break
        yeni_sayfa = 0
        for k in kartlar:
            a = k.select_one('a[href*="/is-ilani/"]')
            if not a:
                continue
            href = a["href"].split("?")[0]
            jid = href.rstrip("/").rsplit("-", 1)[-1]
            yeni_sayfa += 1
            sonuc.append({
                "id": f"kn-{jid}",
                "kaynak": "kariyer",
                "baslik": _metin(k.select_one('[data-test="ad-card-title"]')),
                "sirket": _metin(k.select_one('[data-test="subtitle"]')),
                "konum": _metin(k.select_one('[data-test="location"]')) or k.get("cityname", ""),
                "calisma": " · ".join(x for x in (k.get("workmodeltext"), k.get("worktypetext")) if x),
                "tarih": _goreli_tarih(k.get("time") or _metin(k.select_one('[data-test="ad-date"]'))),
                "url": KN + href,
                "anahtar": anahtar,
            })
        if not yeni_sayfa:
            break
        _bekle(ayar)
    return sonuc


KAYNAKLAR = {"linkedin": linkedin, "kariyer": kariyer}
