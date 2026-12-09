-- 06_sqlite.sql
-- Versi SQLite (mode WAL) dari skema gateway Profil A, memakai data yang sama
-- dengan MariaDB (2.075.240 baris hasil pemetaan, diekspor dari tabel pembacaan).
-- Cara menjalankan (Shell Windows, dari folder D:\tubes_basdat):
--   sqlite3 gw_a.sqlite < sql\06_sqlite.sql
-- Prasyarat: data\node.tsv dan data\pembacaan.tsv hasil ekspor MariaDB (lihat README.md).
-- Alur: pengaturan -> skema -> impor ke staging -> muat (satu transaksi) -> verifikasi
--       -> rencana eksekusi sebelum/sesudah indeks -> ukuran dan WAL.

.bail on
.timer on

-- ===================================================================
-- 1. PENGATURAN
-- ===================================================================
PRAGMA page_size = 4096;        -- harus sebelum tabel pertama; ukuran bawaan SQLite
PRAGMA journal_mode = WAL;      -- mode yang diminta tugas
PRAGMA synchronous = FULL;      -- tiap COMMIT di-sync ke disk (setara innodb_flush_log_at_trx_commit=1)
PRAGMA foreign_keys = ON;

-- ===================================================================
-- 2. SKEMA (sepadan dengan MariaDB: kunci (node_id, waktu_baca))
-- ===================================================================
DROP TABLE IF EXISTS pembacaan;
DROP TABLE IF EXISTS node;

CREATE TABLE node (
  node_id     INTEGER PRIMARY KEY,
  kode_node   TEXT    NOT NULL UNIQUE,
  baris_awal  INTEGER NOT NULL,
  baris_akhir INTEGER NOT NULL
);

-- WITHOUT ROWID: data tersusun menurut PK, seperti indeks klaster InnoDB
CREATE TABLE pembacaan (
  node_id    INTEGER NOT NULL REFERENCES node (node_id),
  waktu_baca TEXT    NOT NULL,   -- 'YYYY-MM-DD HH:MM:SS'
  gap        REAL,               -- kW
  grp        REAL,               -- kVAR
  volt       REAL,               -- V
  gi         REAL,               -- A
  sm1        INTEGER,            -- Wh
  sm2        INTEGER,
  sm3        INTEGER,
  PRIMARY KEY (node_id, waktu_baca),
  CHECK (volt IS NULL OR volt BETWEEN 0 AND 300),
  CHECK (gap  IS NULL OR gap  >= 0)
) WITHOUT ROWID;

-- ===================================================================
-- 3. IMPOR KE STAGING (semua kolom teks, NULL masih tertulis 'NULL')
-- ===================================================================
DROP TABLE IF EXISTS stg_node;
DROP TABLE IF EXISTS stg_pembacaan;
CREATE TABLE stg_node (node_id, kode_node, baris_awal, baris_akhir);
CREATE TABLE stg_pembacaan (node_id, waktu_baca, gap, grp, volt, gi, sm1, sm2, sm3);

.mode tabs
.import data/node.tsv stg_node
.import data/pembacaan.tsv stg_pembacaan

-- ===================================================================
-- 4. MUAT KE TABEL AKHIR (satu transaksi besar)
-- ===================================================================
-- TRIM(..., char(13)) membuang sisa CR di kolom terakhir (akhir baris Windows)
BEGIN;

INSERT INTO node
SELECT CAST(node_id AS INTEGER), kode_node,
       CAST(baris_awal AS INTEGER), CAST(TRIM(baris_akhir, char(13)) AS INTEGER)
FROM stg_node;

-- Urutan staging = urutan berkas = urutan PK, jadi penyisipan berjalan berurutan
INSERT INTO pembacaan
SELECT CAST(node_id AS INTEGER), waktu_baca,
  CASE WHEN gap  = 'NULL' THEN NULL ELSE CAST(gap  AS REAL)    END,
  CASE WHEN grp  = 'NULL' THEN NULL ELSE CAST(grp  AS REAL)    END,
  CASE WHEN volt = 'NULL' THEN NULL ELSE CAST(volt AS REAL)    END,
  CASE WHEN gi   = 'NULL' THEN NULL ELSE CAST(gi   AS REAL)    END,
  CASE WHEN sm1  = 'NULL' THEN NULL ELSE CAST(sm1  AS INTEGER) END,
  CASE WHEN sm2  = 'NULL' THEN NULL ELSE CAST(sm2  AS INTEGER) END,
  CASE WHEN TRIM(sm3, char(13)) = 'NULL' THEN NULL
       ELSE CAST(TRIM(sm3, char(13)) AS INTEGER) END
FROM stg_pembacaan;

COMMIT;

-- Buang staging, kecilkan berkas, dan kosongkan WAL agar ukuran adil
DROP TABLE stg_pembacaan;
DROP TABLE stg_node;
VACUUM;
PRAGMA wal_checkpoint(TRUNCATE);

-- ===================================================================
-- 5. VERIFIKASI (harus sama dengan MariaDB: 2075240 | 25979 | 20 | 57)
-- ===================================================================
.mode column
.headers on
SELECT COUNT(*)                                  AS total_pembacaan FROM pembacaan;
SELECT COUNT(*)                                  AS baris_null_gap  FROM pembacaan WHERE gap IS NULL;
SELECT COUNT(DISTINCT node_id)                   AS jumlah_node     FROM pembacaan;
SELECT COUNT(*)                                  AS baris_anomali   FROM pembacaan WHERE volt < 207 OR volt > 253;
SELECT MIN(waktu_baca) AS awal, MAX(waktu_baca)  AS akhir           FROM pembacaan;
PRAGMA integrity_check;

-- ===================================================================
-- 6. RENCANA EKSEKUSI SEBELUM INDEKS (hanya PRIMARY KEY)
-- ===================================================================
-- Q1: rentang waktu sempit, semua node (satu jam)
EXPLAIN QUERY PLAN
SELECT COUNT(*), AVG(gap) FROM pembacaan
WHERE waktu_baca BETWEEN '2026-01-05 10:00:00' AND '2026-01-05 10:59:59';
SELECT COUNT(*) AS n, AVG(gap) AS rata_gap FROM pembacaan
WHERE waktu_baca BETWEEN '2026-01-05 10:00:00' AND '2026-01-05 10:59:59';

-- Q2: agregasi per node per jam
SELECT COUNT(*) AS jumlah_kelompok FROM (
  SELECT node_id, strftime('%Y-%m-%d %H', waktu_baca) AS jam, AVG(gap), MAX(volt)
  FROM pembacaan GROUP BY node_id, jam);

-- Q3: anomali tegangan (di luar 207-253 V)
SELECT COUNT(*) AS n_anomali FROM pembacaan WHERE volt < 207 OR volt > 253;

-- ===================================================================
-- 7. INDEKS DAN RENCANA SESUDAH INDEKS (sama dengan keputusan MariaDB: idx_waktu)
-- ===================================================================
CREATE INDEX idx_waktu ON pembacaan (waktu_baca);

EXPLAIN QUERY PLAN
SELECT COUNT(*), AVG(gap) FROM pembacaan
WHERE waktu_baca BETWEEN '2026-01-05 10:00:00' AND '2026-01-05 10:59:59';
SELECT COUNT(*) AS n, AVG(gap) AS rata_gap FROM pembacaan
WHERE waktu_baca BETWEEN '2026-01-05 10:00:00' AND '2026-01-05 10:59:59';

-- ===================================================================
-- 8. UKURAN DAN WAL
-- ===================================================================
PRAGMA wal_checkpoint(TRUNCATE);
PRAGMA journal_mode;
PRAGMA page_size;
PRAGMA page_count;
PRAGMA cache_size;     -- negatif = KiB (bawaan -2000, sekitar 2 MB)
SELECT ROUND(page_count * page_size / 1048576.0, 2) AS ukuran_mib
FROM pragma_page_count(), pragma_page_size();
-- Ukuran berkas di disk: periksa dengan  dir gw_a.sqlite*  (utama, -wal, -shm)
