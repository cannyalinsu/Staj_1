#!/bin/sh
# Yedekten geri yükleme. Var olan veriyi SİLER ve yedektekiyle değiştirir.
#   1) docker compose stop web api
#   2) docker compose exec yedek sh /geri-yukle.sh 20261217-030000 --evet
#   3) docker compose start web api
# Önce o anki durumun yedeğini alır (geri dönüş için). Özet (sha256) tutmazsa durur.
set -eu

zaman=${1:-}
onay=${2:-}
hedef=/yedekler
if [ -z "$zaman" ]; then
    echo "Kullanım: sh /geri-yukle.sh <zaman> --evet"
    echo "Yedekler:"; ls -1 "$hedef" | sed -n 's/^mizan-\(.*\)\.dump$/  \1/p'
    exit 2
fi
db="$hedef/mizan-$zaman.dump"
dosya="$hedef/dosyalar-$zaman.tar.gz"
[ -f "$db" ] && [ -f "$dosya" ] || { echo "Yedek bulunamadı: $zaman"; exit 1; }
(cd "$hedef" && sha256sum -c "ozet-$zaman.sha256") || { echo "Özet tutmuyor, yedek bozuk olabilir."; exit 1; }
if [ "$onay" != "--evet" ]; then
    echo "Bu işlem veritabanını ve belge dosyalarını $zaman yedeğiyle DEĞİŞTİRİR."
    echo "Web ve API durdurulmuş olmalı (docker compose stop web api). Onay: sh /geri-yukle.sh $zaman --evet"
    exit 2
fi
if [ "$(psql -h db -U mizan -d mizan -tAc "select count(*) from pg_stat_activity where datname = 'mizan' and usename = 'mizan_app'")" != "0" ]; then
    echo "Uygulama hâlâ bağlı: önce docker compose stop web api"; exit 1
fi

echo "Şimdiki durum yedekleniyor (geri dönüş için)..."
sh /yedekle.sh

echo "Veritabanı geri yükleniyor..."
pg_restore -h db -U mizan -d mizan --clean --if-exists --single-transaction --exit-on-error "$db"

echo "Dosyalar geri yükleniyor..."
gecici=/veri/.geri-yukle
rm -rf "$gecici" && mkdir -p "$gecici"
tar -xzf "$dosya" -C "$gecici"
find /veri/dosyalar -mindepth 1 -delete
cp -a "$gecici/dosyalar/." /veri/dosyalar/
rm -rf "$gecici"
chown -R 1654:1654 /veri/dosyalar   # uygulama kullanıcısı (aspnet imajı APP_UID)

echo "Tamam. Şimdi: docker compose start web api"
