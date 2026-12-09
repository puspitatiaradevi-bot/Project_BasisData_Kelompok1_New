-- 02_load.sql
-- Alur: kosongkan tabel -> muat CSV ke staging -> isi node -> isi pembacaan (satu transaksi)
-- Prasyarat: jalankan 01_schema.sql dulu.
-- Klien harus dibuka dengan: mysql --local-infile=1 -u root -p
-- dan server: SET GLOBAL local_infile = 1;

USE gw_a;

-- Kosongkan tabel dari anak ke induk (agar bisa diulang)
TRUNCATE TABLE anomali_event;
TRUNCATE TABLE ringkasan_jam;
TRUNCATE TABLE pembacaan;
DELETE FROM node;
TRUNCATE TABLE stg_household;

-- 1. Muat CSV ke staging
-- UBAH path sesuai lokasi berkas di komputer Anda (pakai '/', bukan '\')
LOAD DATA LOCAL INFILE 'D:/tubes_basdat/data/household_power_consumption.txt'
INTO TABLE stg_household
FIELDS TERMINATED BY ';'
LINES TERMINATED BY '\r\n'
IGNORE 1 LINES
(tgl, jam, gap, grp, volt, gi, sm1, sm2, sm3);

-- 2. Buat 20 node. Tiap node = 103.762 baris berurutan (19 baris sisa dibuang)
INSERT INTO node (node_id, kode_node, baris_awal, baris_akhir)
SELECT n, CONCAT('N', LPAD(n, 2, '0')), (n-1)*103762 + 1, n*103762
FROM (
  SELECT DISTINCT FLOOR((no_baris - 1) / 103762) + 1 AS n
  FROM stg_household
  WHERE no_baris <= 20 * 103762
) t;

-- 3. Isi pembacaan: node dari blok baris, waktu baru dengan interval 10 detik,
--    '?' menjadi NULL (CASE agar tidak memicu warning konversi)
SET autocommit = 0;

INSERT INTO pembacaan (node_id, waktu_baca, gap, grp, volt, gi, sm1, sm2, sm3)
SELECT
  FLOOR((no_baris - 1) / 103762) + 1,
  '2026-01-01 00:00:00' + INTERVAL (((no_baris - 1) MOD 103762) * 10) SECOND,
  CASE WHEN gap  = '?' THEN NULL ELSE CAST(gap  AS DECIMAL(5,3)) END,
  CASE WHEN grp  = '?' THEN NULL ELSE CAST(grp  AS DECIMAL(4,3)) END,
  CASE WHEN volt = '?' THEN NULL ELSE CAST(volt AS DECIMAL(5,2)) END,
  CASE WHEN gi   = '?' THEN NULL ELSE CAST(gi   AS DECIMAL(3,1)) END,
  CASE WHEN sm1  = '?' THEN NULL ELSE CAST(sm1  AS DECIMAL(3,0)) END,
  CASE WHEN sm2  = '?' THEN NULL ELSE CAST(sm2  AS DECIMAL(3,0)) END,
  CASE WHEN sm3  = '?' THEN NULL ELSE CAST(sm3  AS DECIMAL(3,0)) END
FROM stg_household
WHERE no_baris <= 20 * 103762
ORDER BY no_baris;

COMMIT;
SET autocommit = 1;

-- 4. Verifikasi cepat (harus: 2075240 | 25979 | 20 baris)
SELECT COUNT(*) AS total_pembacaan FROM pembacaan;
SELECT COUNT(*) AS baris_null_gap  FROM pembacaan WHERE gap IS NULL;
SELECT COUNT(DISTINCT node_id) AS jumlah_node FROM pembacaan;
