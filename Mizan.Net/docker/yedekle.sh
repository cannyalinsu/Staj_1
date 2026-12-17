#!/bin/sh
# Mizan yedeği: veritabanı (pg_dump, sıkıştırılmış özel biçim) + belge dosyaları (tar.gz) + SHA-256 özetleri.
# compose "yedek" servisinde her gece çalışır; elle: docker compose exec yedek sh /yedekle.sh
# Yarım yedek bırakmaz: önce .tmp adla yazar, doğrular, sonra adını verir. YEDEK_GUN günden eskiler silinir.
# Oturum anahtarları (mizan-anahtar-*) bilerek yedeklenmez: şifresizdir, kaybolursa yalnız oturumlar düşer.
set -eu

hedef=/yedekler
gun=${YEDEK_GUN:-14}
zaman=$(date +%Y%m%d-%H%M%S)
db="$hedef/mizan-$zaman.dump"
dosya="$hedef/dosyalar-$zaman.tar.gz"

mkdir -p "$hedef"
trap 'rm -f "$db.tmp" "$dosya.tmp"' EXIT

echo "[$(date '+%F %T')] yedek başladı: $zaman"
pg_dump -h db -U mizan -d mizan -Fc -Z 6 -f "$db.tmp"
pg_restore --list "$db.tmp" > /dev/null   # döküm okunabiliyor mu
tar -czf "$dosya.tmp" -C /veri dosyalar
gzip -t "$dosya.tmp"

mv "$db.tmp" "$db"
mv "$dosya.tmp" "$dosya"
(cd "$hedef" && sha256sum "$(basename "$db")" "$(basename "$dosya")" > "ozet-$zaman.sha256")

find "$hedef" -maxdepth 1 -type f \( -name 'mizan-*.dump' -o -name 'dosyalar-*.tar.gz' -o -name 'ozet-*.sha256' \) \
    -mtime +"$gun" -print -delete | sed 's/^/silindi (eski): /'
echo "[$(date '+%F %T')] yedek bitti: veritabanı $(wc -c < "$db") bayt, dosyalar $(wc -c < "$dosya") bayt"
