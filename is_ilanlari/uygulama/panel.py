"""Yerel web paneli (Flask)."""
import datetime as dt

from flask import Flask, abort, jsonify, render_template, request

from . import db, tarayici

app = Flask(__name__)

DURUM_ADI = {
    "yeni": "Yeni", "kaydedildi": "Kaydedildi", "basvuruldu": "Başvuruldu",
    "gorusme": "Görüşme", "teklif": "Teklif", "olumsuz": "Olumsuz", "gizlendi": "Gizlendi",
}
KAYNAK_ADI = {"linkedin": "LinkedIn", "kariyer": "Kariyer.net"}


@app.template_filter("gun")
def gun_filtresi(tarih: str | None) -> str:
    if not tarih:
        return ""
    try:
        fark = (dt.date.today() - dt.date.fromisoformat(tarih[:10])).days
    except ValueError:
        return tarih
    return "bugün" if fark <= 0 else "dün" if fark == 1 else f"{fark} gün önce"


@app.template_filter("zaman")
def zaman_filtresi(ts: float | None) -> str:
    return dt.datetime.fromtimestamp(ts).strftime("%d.%m %H:%M") if ts else ""


@app.get("/")
def anasayfa():
    f = {
        "kaynak": request.args.get("kaynak", ""),
        "durum": request.args.get("durum", "aktif"),
        "q": request.args.get("q", "").strip(),
        "sirala": request.args.get("sirala", "tarih"),
    }
    ilanlar = db.listele(f["kaynak"], f["durum"], f["q"], f["sirala"])
    return render_template(
        "index.html", ilanlar=ilanlar, f=f, sayi=db.sayilar(), son=db.son_tarama(),
        durum_adi=DURUM_ADI, kaynak_adi=KAYNAK_ADI, takip_durumlari=["basvuruldu", "gorusme", "teklif", "olumsuz"],
    )


@app.post("/ilan/<ilan_id>/durum")
def durum(ilan_id):
    try:
        db.durum_degistir(ilan_id, request.json["durum"])
    except (KeyError, ValueError):
        abort(400)
    return jsonify(ok=True, sayi=db.sayilar())


@app.post("/ilan/<ilan_id>/not")
def notu(ilan_id):
    db.not_kaydet(ilan_id, request.json.get("notu", ""))
    return jsonify(ok=True)


@app.post("/tara")
def tara():
    return jsonify(basladi=tarayici.arka_planda_tara())


@app.get("/tara/durum")
def tara_durum():
    son = db.son_tarama()
    return jsonify(
        calisiyor=tarayici.durum["calisiyor"], mesaj=tarayici.durum["mesaj"],
        son=dict(son) if son else None,
    )
