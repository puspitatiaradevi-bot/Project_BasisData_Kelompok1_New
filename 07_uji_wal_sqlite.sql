-- 07_uji_wal_sqlite.sql
-- Mengukur tulis ke berkas WAL SQLite selama satu hari beban (172.800 baris) untuk tiga pola commit:
--   B: satu transaksi per tik 10 detik (20 baris, 8.640 COMMIT)   <- pola yang dipilih
--   C: satu transaksi per menit (120 baris, 1.440 COMMIT)
--   A: satu COMMIT per baris (172.800 COMMIT)
-- Cara menjalankan (Shell Windows, dari folder D:\tubes_basdat):
--   copy gw_a.sqlite uji_wal.sqlite
--   D:\tubes_basdat\sqlite\sqlite3.exe uji_wal.sqlite < sql\07_uji_wal_sqlite.sql > hasil_07_uji_wal.txt
--   del uji_wal.sqlite* uji_wal_A.sql uji_wal_B.sql uji_wal_C.sql
-- Jangan dijalankan pada gw_a.sqlite asli. Skrip membuat berkas uji_wal_*.sql (pernyataan INSERT harian),
-- menjalankannya, lalu mengosongkan baris uji. Baca hasil: PRAGMA wal_checkpoint mengembalikan
-- busy | log | checkpointed; angka 'log' = jumlah frame. Tulis WAL = log x 4.120 byte.
-- wal_autocheckpoint = 0 agar seluruh frame hari itu tetap terhitung; synchronous = OFF
-- karena jumlah frame tidak bergantung pada fsync.

.bail on
PRAGMA journal_mode = WAL;
PRAGMA synchronous = OFF;
PRAGMA wal_autocheckpoint = 0;
PRAGMA wal_checkpoint(TRUNCATE);
SELECT COUNT(*) AS baris_awal FROM pembacaan;      -- harus 2075240

-- ===================================================================
-- Pola B: satu transaksi per tik (20 baris)
-- ===================================================================
.output uji_wal_B.sql
WITH RECURSIVE t(k) AS (SELECT 0 UNION ALL SELECT k+1 FROM t WHERE k < 8639),
     n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i < 20)
SELECT 'BEGIN;INSERT INTO pembacaan VALUES ' || group_concat('(' || i || ',''' || datetime('2026-03-01 00:00:00', '+' || (k*10) || ' seconds') || ''',' || printf('%.3f', 1.0 + ((k*7+i) % 900)/1000.0) || ',' || printf('%.3f', 0.1 + ((k+i) % 300)/1000.0) || ',' || printf('%.2f', 238.0 + ((k*3+i) % 900)/100.0) || ',' || printf('%.2f', 4.05 + ((k+i) % 40)/10.0) || ',0,1,17' || ')', ',') || ';COMMIT;'
FROM t, n GROUP BY k ORDER BY k;
.output stdout
.read uji_wal_B.sql
.print Pola B: kolom log = jumlah frame di berkas WAL (tiap frame = 4096 + 24 = 4120 byte)
PRAGMA wal_checkpoint(PASSIVE);
DELETE FROM pembacaan WHERE waktu_baca >= '2026-03-01';
PRAGMA wal_checkpoint(TRUNCATE);

-- ===================================================================
-- Pola C: satu transaksi per menit (120 baris)
-- ===================================================================
.output uji_wal_C.sql
WITH RECURSIVE t(k) AS (SELECT 0 UNION ALL SELECT k+1 FROM t WHERE k < 8639),
     n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i < 20)
SELECT 'BEGIN;INSERT INTO pembacaan VALUES ' || group_concat('(' || i || ',''' || datetime('2026-03-01 00:00:00', '+' || (k*10) || ' seconds') || ''',' || printf('%.3f', 1.0 + ((k*7+i) % 900)/1000.0) || ',' || printf('%.3f', 0.1 + ((k+i) % 300)/1000.0) || ',' || printf('%.2f', 238.0 + ((k*3+i) % 900)/100.0) || ',' || printf('%.2f', 4.05 + ((k+i) % 40)/10.0) || ',0,1,17' || ')', ',') || ';COMMIT;'
FROM t, n GROUP BY k/6 ORDER BY k/6;
.output stdout
.read uji_wal_C.sql
.print Pola C: kolom log = jumlah frame di berkas WAL (tiap frame = 4096 + 24 = 4120 byte)
PRAGMA wal_checkpoint(PASSIVE);
DELETE FROM pembacaan WHERE waktu_baca >= '2026-03-01';
PRAGMA wal_checkpoint(TRUNCATE);

-- ===================================================================
-- Pola A: satu COMMIT per baris
-- ===================================================================
.output uji_wal_A.sql
WITH RECURSIVE t(k) AS (SELECT 0 UNION ALL SELECT k+1 FROM t WHERE k < 8639),
     n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i < 20)
SELECT 'BEGIN;INSERT INTO pembacaan VALUES ' || '(' || i || ',''' || datetime('2026-03-01 00:00:00', '+' || (k*10) || ' seconds') || ''',' || printf('%.3f', 1.0 + ((k*7+i) % 900)/1000.0) || ',' || printf('%.3f', 0.1 + ((k+i) % 300)/1000.0) || ',' || printf('%.2f', 238.0 + ((k*3+i) % 900)/100.0) || ',' || printf('%.2f', 4.05 + ((k+i) % 40)/10.0) || ',0,1,17' || ')' || ';COMMIT;'
FROM t, n ORDER BY k, i;
.output stdout
.read uji_wal_A.sql
.print Pola A: kolom log = jumlah frame di berkas WAL (tiap frame = 4096 + 24 = 4120 byte)
PRAGMA wal_checkpoint(PASSIVE);
DELETE FROM pembacaan WHERE waktu_baca >= '2026-03-01';
PRAGMA wal_checkpoint(TRUNCATE);

SELECT COUNT(*) AS baris_akhir FROM pembacaan;     -- harus kembali 2075240
