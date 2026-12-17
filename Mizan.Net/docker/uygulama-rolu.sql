-- Uygulama rolü: web ve API bununla bağlanır. Süper değil, tablo oluşturamaz; yalnız veri okur/yazar.
-- Tablolar "mizan" (sahip) rolünündür; migration onunla çalışır (compose: migrate servisi). Tekrar çalıştırılabilir.
-- Şifre psql değişkeniyle gelir: psql -v pw=... -f uygulama-rolu.sql
\set ON_ERROR_STOP on
SELECT 'CREATE ROLE mizan_app LOGIN' WHERE NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'mizan_app') \gexec
ALTER ROLE mizan_app WITH LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION PASSWORD :'pw';
REVOKE CREATE ON SCHEMA public FROM PUBLIC;
GRANT CONNECT ON DATABASE mizan TO mizan_app;
GRANT USAGE ON SCHEMA public TO mizan_app;
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO mizan_app;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO mizan_app;
ALTER DEFAULT PRIVILEGES FOR ROLE mizan IN SCHEMA public GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO mizan_app;
ALTER DEFAULT PRIVILEGES FOR ROLE mizan IN SCHEMA public GRANT USAGE, SELECT ON SEQUENCES TO mizan_app;
