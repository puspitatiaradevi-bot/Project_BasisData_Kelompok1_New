-- 05_objects.sql
-- Objek basis data untuk arus data:
--   1. Trigger trg_pembacaan_anomali: tiap INSERT di pembacaan dengan tegangan
--      di luar 207-253 V (230 V +-10%, EN 50160) dicatat ke anomali_event.
--   2. Procedure ringkas_jam: meringkas pembacaan per node per jam ke ringkasan_jam
--      (untuk Q2 dan bahan downsampling).
-- Prasyarat: 01_schema.sql, 02_load.sql, 03_workload.sql sudah dijalankan.

USE gw_a;

-- ===================================================================
-- 1. TRIGGER ANOMALI
-- ===================================================================
DROP TRIGGER IF EXISTS trg_pembacaan_anomali;

DELIMITER //
CREATE TRIGGER trg_pembacaan_anomali
AFTER INSERT ON pembacaan
FOR EACH ROW
BEGIN
  -- NULL (pembacaan kosong) tidak dianggap anomali
  IF NEW.volt IS NOT NULL AND (NEW.volt < 207 OR NEW.volt > 253) THEN
    -- INSERT IGNORE: kirim ulang data yang sama tidak menggandakan event
    INSERT IGNORE INTO anomali_event (node_id, waktu_baca, volt)
    VALUES (NEW.node_id, NEW.waktu_baca, NEW.volt);
  END IF;
END//
DELIMITER ;

-- Data lama dimuat sebelum trigger ada, jadi isi event-nya sekali (aman diulang)
INSERT IGNORE INTO anomali_event (node_id, waktu_baca, volt)
SELECT node_id, waktu_baca, volt
FROM pembacaan
WHERE volt < 207 OR volt > 253;

SELECT COUNT(*) AS jumlah_event FROM anomali_event;          -- harus 57

-- Uji trigger: dua baris dimasukkan, lalu dibatalkan (ROLLBACK) agar data bersih
START TRANSACTION;
INSERT INTO pembacaan (node_id, waktu_baca, gap, grp, volt, gi, sm1, sm2, sm3)
VALUES (1, '2026-02-01 00:00:00', 1.000, 0.100, 260.00, 4.0, 0, 0, 0),   -- anomali
       (1, '2026-02-01 00:00:10', 1.000, 0.100, 240.00, 4.0, 0, 0, 0);   -- normal
SELECT * FROM anomali_event WHERE waktu_baca >= '2026-02-01';             -- harus 1 baris (260 V)
ROLLBACK;
SELECT COUNT(*) AS jumlah_event_setelah_uji FROM anomali_event;           -- tetap 57

-- ===================================================================
-- 2. PROCEDURE RINGKASAN PER JAM
-- ===================================================================
DROP PROCEDURE IF EXISTS ringkas_jam;

DELIMITER //
CREATE PROCEDURE ringkas_jam(IN p_awal DATETIME, IN p_akhir DATETIME)
BEGIN
  -- Meringkas pembacaan pada [p_awal, p_akhir); beri batas kelipatan jam penuh.
  -- REPLACE membuat procedure aman dijalankan ulang (hasil tidak ganda).
  REPLACE INTO ringkasan_jam
    (node_id, jam, n_valid, n_null, gap_avg, gap_max, volt_min, volt_avg, volt_max)
  SELECT node_id,
         waktu_baca - INTERVAL (MINUTE(waktu_baca) * 60 + SECOND(waktu_baca)) SECOND AS jam,
         COUNT(gap),
         COUNT(*) - COUNT(gap),
         ROUND(AVG(gap), 3),
         MAX(gap),
         MIN(volt),
         ROUND(AVG(volt), 2),
         MAX(volt)
  FROM pembacaan
  WHERE waktu_baca >= p_awal AND waktu_baca < p_akhir
  GROUP BY node_id, jam;
END//
DELIMITER ;

CALL ringkas_jam('2026-01-01 00:00:00', '2026-01-14 00:00:00');
SELECT COUNT(*) AS jumlah_ringkasan FROM ringkasan_jam;      -- harus 5780 (20 node x 289 jam)

-- ===================================================================
-- 3. PEMBUKTIAN: Q2 dan Q3 SESUDAH MEMAKAI OBJEK DI ATAS
-- ===================================================================
-- Q2 dari tabel ringkasan (bandingkan dengan Q2 di 03_workload.sql)
ANALYZE SELECT node_id, jam, gap_avg, volt_max FROM ringkasan_jam;

-- Q3 dari tabel event (bandingkan dengan Q3 di 03_workload.sql)
ANALYZE SELECT node_id, waktu_baca, volt FROM anomali_event;

-- Hasil event harus sama dengan hasil query langsung ke pembacaan
SELECT (SELECT COUNT(*) FROM anomali_event) AS di_event,
       (SELECT COUNT(*) FROM pembacaan WHERE volt < 207 OR volt > 253) AS di_tabel;

-- ===================================================================
-- 4. HAK EXECUTE UNTUK AKUN PENCATAT
-- ===================================================================
-- role_pencatat dibuat di 04_security.sql, jadi 04 harus dijalankan sebelum 05.
-- Procedure berjalan dengan hak pembuatnya, tetapi hanya menulis ringkasan_jam.
GRANT EXECUTE ON PROCEDURE gw_a.ringkas_jam TO role_pencatat;
SHOW GRANTS FOR role_pencatat;
