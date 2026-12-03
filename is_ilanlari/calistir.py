"""İş ilanı takip aracı.

  python calistir.py          -> paneli aç (http://127.0.0.1:5050)
  python calistir.py --tara   -> sadece tara, özeti yaz (zamanlanmış görev için)
"""
import sys
import threading
import webbrowser

from uygulama import tarayici


def main() -> None:
    if "--tara" in sys.argv:
        yeni, toplam, hata = tarayici.tara()
        if hata:
            print("Uyarı:", hata)
        sys.exit(0)

    from uygulama.panel import app

    port = tarayici.ayar_oku().get("port", 5050)
    url = f"http://127.0.0.1:{port}"
    tarayici.zamanlayici_baslat()
    if "--tarayici-acma" not in sys.argv:
        threading.Timer(1.0, webbrowser.open, (url,)).start()
    print(f"Panel: {url}  (kapatmak için Ctrl+C)")
    app.run(host="127.0.0.1", port=port, debug=False)


if __name__ == "__main__":
    main()
