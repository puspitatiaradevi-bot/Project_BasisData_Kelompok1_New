-- 01_schema.sql
-- Kelompok 1 | Profil A (Hemat) | Dataset UCI Household Electric Power Consumption
-- Alur: buat database -> hapus tabel lama -> staging -> node -> pembacaan
--       -> anomali_event -> ringkasan_jam
-- Aman dijalankan ulang dari database kosong maupun yang sudah ada.

CREATE DATABASE IF NOT EXISTS gw_a;
USE gw_a;

-- Hapus dari anak ke induk (ada FK ke node)
DROP TABLE IF EXISTS anomali_event;
DROP TABLE IF EXISTS ringkasan_jam;
DROP TABLE IF EXISTS pembacaan;
DROP TABLE IF EXISTS node;
DROP TABLE IF EXISTS stg_household;

-- Staging: semua kolom teks agar tanda '?' tidak error saat CSV dimuat
CREATE TABLE stg_household (
  no_baris INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,  -- urutan asli berkas
  tgl VARCHAR(10), jam VARCHAR(8),
  gap VARCHAR(10), grp VARCHAR(10), volt VARCHAR(10), gi VARCHAR(10),
  sm1 VARCHAR(10), sm2 VARCHAR(10), sm3 VARCHAR(10)
) ENGINE=InnoDB;

-- Daftar 20 node gateway (satu baris per node, dengan rentang baris dataset)
CREATE TABLE node (
  node_id     TINYINT UNSIGNED NOT NULL PRIMARY KEY,
  kode_node   VARCHAR(8)       NOT NULL UNIQUE,
  baris_awal  INT UNSIGNED     NOT NULL,   -- no_baris dataset awal segmen
  baris_akhir INT UNSIGNED     NOT NULL
) ENGINE=InnoDB;

-- Tabel fakta: satu baris per pembacaan sensor per node
CREATE TABLE pembacaan (
  node_id    TINYINT UNSIGNED NOT NULL,
  waktu_baca DATETIME         NOT NULL,
  gap        DECIMAL(5,3)     NULL,   -- Global_active_power (kW)
  grp        DECIMAL(4,3)     NULL,   -- Global_reactive_power (kVAR)
  volt       DECIMAL(5,2)     NULL,   -- Voltage (V)
  gi         DECIMAL(3,1)     NULL,   -- Global_intensity (A)
  sm1        TINYINT UNSIGNED NULL,   -- Sub_metering_1 (Wh)
  sm2        TINYINT UNSIGNED NULL,   -- Sub_metering_2 (Wh)
  sm3        TINYINT UNSIGNED NULL,   -- Sub_metering_3 (Wh)
  PRIMARY KEY (node_id, waktu_baca),
  CONSTRAINT fk_pemb_node FOREIGN KEY (node_id) REFERENCES node (node_id),
  CONSTRAINT chk_volt CHECK (volt IS NULL OR volt BETWEEN 0 AND 300),
  CONSTRAINT chk_gap  CHECK (gap  IS NULL OR gap  >= 0)
) ENGINE=InnoDB;

-- Event anomali tegangan (di luar 207-253 V), diisi trigger di 05_objects.sql.
-- Sengaja tanpa FK ke pembacaan: event harus bertahan setelah data mentah
-- dihapus oleh kebijakan retensi, maka volt disalin sebagai bukti.
CREATE TABLE anomali_event (
  node_id    TINYINT UNSIGNED NOT NULL,
  waktu_baca DATETIME         NOT NULL,
  volt       DECIMAL(5,2)     NOT NULL,
  PRIMARY KEY (node_id, waktu_baca),
  CONSTRAINT fk_anom_node FOREIGN KEY (node_id) REFERENCES node (node_id)
) ENGINE=InnoDB;

-- Ringkasan per node per jam, diisi procedure ringkas_jam di 05_objects.sql
CREATE TABLE ringkasan_jam (
  node_id  TINYINT UNSIGNED  NOT NULL,
  jam      DATETIME          NOT NULL,   -- awal jam
  n_valid  SMALLINT UNSIGNED NOT NULL,   -- pembacaan berisi nilai
  n_null   SMALLINT UNSIGNED NOT NULL,   -- pembacaan kosong ('?')
  gap_avg  DECIMAL(6,3)      NULL,
  gap_max  DECIMAL(5,3)      NULL,
  volt_min DECIMAL(5,2)      NULL,
  volt_avg DECIMAL(6,2)      NULL,
  volt_max DECIMAL(5,2)      NULL,
  PRIMARY KEY (node_id, jam),
  CONSTRAINT fk_ring_node FOREIGN KEY (node_id) REFERENCES node (node_id)
) ENGINE=InnoDB;
