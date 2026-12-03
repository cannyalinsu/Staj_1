"""SQLite deposu: ilanlar ve tarama geçmişi."""
import sqlite3
import time
from pathlib import Path

DB_YOLU = Path(__file__).resolve().parent.parent / "veri" / "ilanlar.db"

DURUMLAR = ["yeni", "kaydedildi", "basvuruldu", "gorusme", "teklif", "olumsuz", "gizlendi"]

_SEMA = """
CREATE TABLE IF NOT EXISTS ilan(
  id TEXT PRIMARY KEY,
  kaynak TEXT NOT NULL,
  baslik TEXT NOT NULL,
  sirket TEXT,
  konum TEXT,
  calisma TEXT,
  tarih TEXT,
  url TEXT NOT NULL,
  anahtar TEXT,
  ilk_gorulme REAL,
  son_gorulme REAL,
  durum TEXT NOT NULL DEFAULT 'yeni',
  notu TEXT NOT NULL DEFAULT '',
  basvuru_zamani REAL
);
CREATE INDEX IF NOT EXISTS ilan_durum ON ilan(durum);
CREATE TABLE IF NOT EXISTS tarama(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  zaman REAL, yeni INTEGER, toplam INTEGER, hata TEXT
);
"""


def baglan() -> sqlite3.Connection:
    DB_YOLU.parent.mkdir(exist_ok=True)
    con = sqlite3.connect(DB_YOLU)
    con.row_factory = sqlite3.Row
    con.executescript(_SEMA)
    return con


def kaydet(ilanlar: list[dict]) -> int:
    """İlanları ekler/günceller, yeni eklenen sayısını döner."""
    simdi = time.time()
    yeni = 0
    with baglan() as con:
        for i in ilanlar:
            var = con.execute("SELECT 1 FROM ilan WHERE id=?", (i["id"],)).fetchone()
            if var:
                con.execute(
                    "UPDATE ilan SET son_gorulme=?, tarih=COALESCE(?, tarih) WHERE id=?",
                    (simdi, i.get("tarih"), i["id"]),
                )
                continue
            con.execute(
                "INSERT INTO ilan(id,kaynak,baslik,sirket,konum,calisma,tarih,url,anahtar,"
                "ilk_gorulme,son_gorulme) VALUES(?,?,?,?,?,?,?,?,?,?,?)",
                (i["id"], i["kaynak"], i["baslik"], i.get("sirket"), i.get("konum"),
                 i.get("calisma"), i.get("tarih"), i["url"], i.get("anahtar"), simdi, simdi),
            )
            yeni += 1
    return yeni


def tarama_kaydet(yeni: int, toplam: int, hata: str | None) -> None:
    with baglan() as con:
        con.execute("INSERT INTO tarama(zaman,yeni,toplam,hata) VALUES(?,?,?,?)",
                    (time.time(), yeni, toplam, hata))


def son_tarama() -> sqlite3.Row | None:
    with baglan() as con:
        return con.execute("SELECT * FROM tarama ORDER BY id DESC LIMIT 1").fetchone()


def listele(kaynak: str = "", durum: str = "aktif", arama: str = "", sirala: str = "tarih"):
    kosul, arg = [], []
    if kaynak:
        kosul.append("kaynak=?"); arg.append(kaynak)
    if durum == "aktif":
        kosul.append("durum IN ('yeni','kaydedildi')")
    elif durum == "takip":
        kosul.append("durum IN ('basvuruldu','gorusme','teklif','olumsuz')")
    elif durum in DURUMLAR:
        kosul.append("durum=?"); arg.append(durum)
    if arama:
        kosul.append("(baslik LIKE ? OR sirket LIKE ? OR konum LIKE ?)")
        arg += [f"%{arama}%"] * 3
    where = ("WHERE " + " AND ".join(kosul)) if kosul else ""
    order = {
        "tarih": "COALESCE(tarih,'') DESC, ilk_gorulme DESC",
        "yeni": "ilk_gorulme DESC",
        "sirket": "sirket COLLATE NOCASE",
        "basvuru": "basvuru_zamani DESC",
    }.get(sirala, "COALESCE(tarih,'') DESC")
    with baglan() as con:
        return con.execute(f"SELECT * FROM ilan {where} ORDER BY {order} LIMIT 500", arg).fetchall()


def sayilar() -> dict:
    with baglan() as con:
        rows = con.execute("SELECT durum, COUNT(*) n FROM ilan GROUP BY durum").fetchall()
    d = {r["durum"]: r["n"] for r in rows}
    d["aktif"] = d.get("yeni", 0) + d.get("kaydedildi", 0)
    d["takip"] = sum(d.get(k, 0) for k in ("basvuruldu", "gorusme", "teklif", "olumsuz"))
    return d


def durum_degistir(ilan_id: str, durum: str) -> None:
    if durum not in DURUMLAR:
        raise ValueError(durum)
    with baglan() as con:
        if durum == "basvuruldu":
            con.execute("UPDATE ilan SET durum=?, basvuru_zamani=COALESCE(basvuru_zamani, ?) WHERE id=?",
                        (durum, time.time(), ilan_id))
        else:
            con.execute("UPDATE ilan SET durum=? WHERE id=?", (durum, ilan_id))


def not_kaydet(ilan_id: str, notu: str) -> None:
    with baglan() as con:
        con.execute("UPDATE ilan SET notu=? WHERE id=?", (notu[:2000], ilan_id))
