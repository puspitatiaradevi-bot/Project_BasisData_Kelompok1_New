-- 03_workload.sql
-- Tiga query beban kerja, masing-masing dijalankan tanpa indeks sekunder (A)
-- lalu sesudah indeks (C):
--   Q1 rentang waktu lintas node (Q1a satu jam, Q1b satu hari)
--   Q2 agregasi per node per jam
--   Q3 anomali tegangan: di luar 207-253 V (230 V +-10%, rujukan EN 50160)
-- Baca kolom: type (ALL = full scan, range = rentang indeks), key (NULL = tanpa indeks),
--             rows (estimasi), r_rows (aktual), dan waktu eksekusi.
-- Prasyarat: 01_schema.sql dan 02_load.sql sudah dijalankan.

USE gw_a;

-- ===================================================================
-- A. SEBELUM INDEKS (hanya PRIMARY KEY)
-- ===================================================================
DROP INDEX IF EXISTS idx_waktu ON pembacaan;
DROP INDEX IF EXISTS idx_volt  ON pembacaan;
SHOW INDEX FROM pembacaan;

-- Q1a: rentang waktu sempit, semua node (satu jam)
ANALYZE SELECT COUNT(*) AS n, AVG(gap) AS rata_gap
FROM pembacaan
WHERE waktu_baca BETWEEN '2026-01-05 10:00:00' AND '2026-01-05 10:59:59';

-- Q1b: rentang waktu lebar, semua node (satu hari)
ANALYZE SELECT COUNT(*) AS n, AVG(gap) AS rata_gap
FROM pembacaan
WHERE waktu_baca BETWEEN '2026-01-05 00:00:00' AND '2026-01-05 23:59:59';

-- Q2: agregasi per node per jam
ANALYZE SELECT node_id,
       DATE_FORMAT(waktu_baca, '%Y-%m-%d %H') AS jam,
       AVG(gap) AS rata_gap,
       MAX(volt) AS volt_maks
FROM pembacaan
GROUP BY node_id, DATE_FORMAT(waktu_baca, '%Y-%m-%d %H');

-- Q3: pencarian anomali tegangan
ANALYZE SELECT node_id, waktu_baca, volt
FROM pembacaan
WHERE volt < 207 OR volt > 253;

-- ===================================================================
-- B. BUAT INDEKS
-- ===================================================================
CREATE INDEX idx_waktu ON pembacaan (waktu_baca);   -- untuk Q1
CREATE INDEX idx_volt  ON pembacaan (volt);         -- uji untuk Q3
SHOW INDEX FROM pembacaan;

-- ===================================================================
-- C. SESUDAH INDEKS
-- ===================================================================
ANALYZE SELECT COUNT(*) AS n, AVG(gap) AS rata_gap
FROM pembacaan
WHERE waktu_baca BETWEEN '2026-01-05 10:00:00' AND '2026-01-05 10:59:59';

ANALYZE SELECT COUNT(*) AS n, AVG(gap) AS rata_gap
FROM pembacaan
WHERE waktu_baca BETWEEN '2026-01-05 00:00:00' AND '2026-01-05 23:59:59';

ANALYZE SELECT node_id,
       DATE_FORMAT(waktu_baca, '%Y-%m-%d %H') AS jam,
       AVG(gap) AS rata_gap,
       MAX(volt) AS volt_maks
FROM pembacaan
GROUP BY node_id, DATE_FORMAT(waktu_baca, '%Y-%m-%d %H');

ANALYZE SELECT node_id, waktu_baca, volt
FROM pembacaan
WHERE volt < 207 OR volt > 253;

-- ===================================================================
-- D. KEPUTUSAN INDEKS
-- ===================================================================
-- idx_waktu dipertahankan. idx_volt dihapus: biaya tulisnya tinggi (lihat uji
-- pada laporan). Q3 dilayani tabel anomali_event dari trigger (05_objects.sql).
DROP INDEX idx_volt ON pembacaan;

-- Selektivitas Q3, untuk dibandingkan dengan r_rows (harus 57)
SELECT COUNT(*) AS baris_anomali FROM pembacaan WHERE volt < 207 OR volt > 253;
SHOW INDEX FROM pembacaan;
