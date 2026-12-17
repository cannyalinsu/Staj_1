# Mizan web paneli ya da mobil API'si. PROJE: Mizan.Web | Mizan.Api (compose.yaml verir).
FROM mcr.microsoft.com/dotnet/sdk:11.0 AS build
ARG PROJE
WORKDIR /src
COPY .editorconfig Directory.Build.props global.json Mizan.slnx ./
COPY src/ src/
RUN dotnet publish "src/${PROJE}/${PROJE}.csproj" -c Release -o /out -p:UseAppHost=false
# Disk dolarken dosyalar boş yazılabilir (bir kez oldu: CSS 0 bayt, sayfa stilsiz): boş CSS/JS/model varsa dur.
RUN bos=$(find /out -type f -size 0 \( -name '*.css' -o -name '*.js' -o -name '*.onnx' -o -name '*.dll' \)); \
    if [ -n "$bos" ]; then echo "Boş yayın dosyası (disk dolu mu?):"; echo "$bos"; exit 1; fi

# Debian tabanlı: Türkçe kültür için ICU, OCR (ONNX) ve SkiaSharp için glibc gerekir.
FROM mcr.microsoft.com/dotnet/aspnet:11.0
ARG PROJE
# Kalıcı klasörler: boş adlandırılmış birim ilk bağlanışta bu sahipliği alır (uygulama root değil).
USER root
RUN mkdir -p /veri/dosyalar /veri/anahtarlar /veri/eposta && chown -R "$APP_UID" /veri
USER $APP_UID
WORKDIR /app
COPY --from=build /out .
ENV ASPNETCORE_HTTP_PORTS=8080 \
    TZ=Europe/Istanbul \
    MIZAN_DLL=${PROJE}.dll
EXPOSE 8080
ENTRYPOINT ["sh", "-c", "exec dotnet \"$MIZAN_DLL\""]
