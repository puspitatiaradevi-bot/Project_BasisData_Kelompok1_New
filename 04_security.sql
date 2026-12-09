-- 04_security.sql
-- Hak akses minimum untuk dua akun:
--   gw_pencatat  : akun gateway yang menulis pembacaan (INSERT saja)
--   gw_dashboard : akun dashboard yang hanya membaca ringkasan dan event
-- Alur: hapus akun lama -> buat role -> beri hak pada role -> buat akun -> pasang role
-- Prasyarat: 01_schema.sql sudah dijalankan. Dijalankan oleh root.
-- Catatan: GRANT EXECUTE pada procedure ringkas_jam ada di akhir 05_objects.sql,
--          karena procedure baru ada setelah 05 dijalankan.
-- GANTI kedua password sebelum dipakai di luar uji. Jangan tulis password asli di laporan.

DROP USER IF EXISTS 'gw_pencatat'@'localhost';
DROP USER IF EXISTS 'gw_dashboard'@'localhost';
DROP ROLE IF EXISTS role_pencatat;
DROP ROLE IF EXISTS role_dashboard;

CREATE ROLE role_pencatat;
CREATE ROLE role_dashboard;

-- Pencatat: hanya INSERT pada pembacaan (tanpa SELECT/UPDATE/DELETE).
-- Trigger anomali menulis ke anomali_event dengan hak pembuatnya (root), jadi
-- pencatat tidak perlu hak apa pun pada anomali_event.
GRANT INSERT ON gw_a.pembacaan TO role_pencatat;

-- Dashboard: hanya SELECT pada node, ringkasan_jam, dan anomali_event.
-- Tabel pembacaan (data mentah) sengaja tidak dibuka agar kueri dashboard
-- tidak memindai jutaan baris di gateway 256 MB.
GRANT SELECT ON gw_a.node          TO role_dashboard;
GRANT SELECT ON gw_a.ringkasan_jam TO role_dashboard;
GRANT SELECT ON gw_a.anomali_event TO role_dashboard;

-- Akun dibatasi ke localhost (gateway lokal)
CREATE USER 'gw_pencatat'@'localhost'  IDENTIFIED BY 'ganti_password_pencatat_1!';
CREATE USER 'gw_dashboard'@'localhost' IDENTIFIED BY 'ganti_password_dashboard_1!';

GRANT role_pencatat  TO 'gw_pencatat'@'localhost';
GRANT role_dashboard TO 'gw_dashboard'@'localhost';
SET DEFAULT ROLE role_pencatat  FOR 'gw_pencatat'@'localhost';
SET DEFAULT ROLE role_dashboard FOR 'gw_dashboard'@'localhost';

-- Verifikasi hak yang diberikan
SHOW GRANTS FOR role_pencatat;
SHOW GRANTS FOR role_dashboard;
SHOW GRANTS FOR 'gw_pencatat'@'localhost';
SHOW GRANTS FOR 'gw_dashboard'@'localhost';

-- Tidak diberikan pada kedua akun: UPDATE, DELETE, DROP, ALTER, CREATE, INDEX,
-- TRIGGER, FILE, PROCESS, SUPER, GRANT OPTION, dan akses ke stg_household.
