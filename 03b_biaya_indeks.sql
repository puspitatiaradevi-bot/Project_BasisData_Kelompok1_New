-- 03b_biaya_indeks.sql
-- Mengukur biaya indeks terhadap penulisan: muat ulang pembacaan dari staging
-- dengan tiga konfigurasi, lalu bandingkan waktu, byte tulis, dan ukuran.
--   K1: hanya PK
--   K2: PK + idx_waktu
--   K3: PK + idx_waktu + idx_volt   (keadaan akhir yang direncanakan)
-- Catat: waktu "Query OK (... sec)" pada INSERT, selisih Innodb_data_written,
-- dan data_length / index_length di akhir tiap konfigurasi.
-- Prasyarat: stg_household masih terisi (02_load.sql sudah dijalankan).

USE gw_a;

-- Pastikan keadaan awal bersih: tanpa indeks sekunder
DROP INDEX IF EXISTS idx_waktu ON pembacaan;
DROP INDEX IF EXISTS idx_volt  ON pembacaan;

-- ===================================================================
-- K1: hanya PK
-- ===================================================================
TRUNCATE TABLE pembacaan;
SHOW GLOBAL STATUS LIKE 'Innodb_data_written';   -- catat nilai SEBELUM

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

SELECT SLEEP(10);                                -- beri waktu flush ke disk
SHOW GLOBAL STATUS LIKE 'Innodb_data_written';   -- catat nilai SESUDAH
ANALYZE TABLE pembacaan;
SELECT 'K1' AS konfigurasi, data_length, index_length
FROM information_schema.TABLES
WHERE table_schema = 'gw_a' AND table_name = 'pembacaan';

-- ===================================================================
-- K2: PK + idx_waktu
-- ===================================================================
TRUNCATE TABLE pembacaan;
CREATE INDEX idx_waktu ON pembacaan (waktu_baca);   -- tabel kosong, cepat
SHOW GLOBAL STATUS LIKE 'Innodb_data_written';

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

SELECT SLEEP(10);
SHOW GLOBAL STATUS LIKE 'Innodb_data_written';
ANALYZE TABLE pembacaan;
SELECT 'K2' AS konfigurasi, data_length, index_length
FROM information_schema.TABLES
WHERE table_schema = 'gw_a' AND table_name = 'pembacaan';

-- ===================================================================
-- K3: PK + idx_waktu + idx_volt
-- ===================================================================
TRUNCATE TABLE pembacaan;
-- idx_waktu sudah ada dari K2 (TRUNCATE tidak menghapus indeks), cukup tambah idx_volt
CREATE INDEX idx_volt  ON pembacaan (volt);
SHOW GLOBAL STATUS LIKE 'Innodb_data_written';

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

SELECT SLEEP(10);
SHOW GLOBAL STATUS LIKE 'Innodb_data_written';
ANALYZE TABLE pembacaan;
SELECT 'K3' AS konfigurasi, data_length, index_length
FROM information_schema.TABLES
WHERE table_schema = 'gw_a' AND table_name = 'pembacaan';

-- Keadaan akhir skrip = K3 (PK + idx_waktu + idx_volt)
SHOW INDEX FROM pembacaan;
