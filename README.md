# Perancang Penyimpanan Edge Gateway: Kelompok 1 (Profil A, Hemat)

Tugas Besar Sistem Basis Data, Teknik Komputer, Universitas Jenderal Soedirman.
Dosen pengampu: Nurul Tiara Kadir, S.Kom., M.Eng.

Anggota: Tiara Puspita Devi (H1H025006), Muhammad Yazid Aqil Akhsani (H1H025008), Muhamad Aulia Urrahman (H1H025018), Zafan Ahmad Rau (H1H025022), Dimas Adi Saputra (H1H025026), Nevita Rahma Hidayati (H1H025035).

## 1. Ringkasan

Paket ini membangun penyimpanan data untuk satu edge gateway **Profil A (Hemat)**: 20 node, interval baca 10 detik, 172.800 baris per hari, microSD 8 GB (1.000 siklus P/E), RAM 256 MB, buffer pool maksimum 64 MB.

- **Dataset:** UCI Individual Household Electric Power Consumption (Hebrail & Bérard, EDF R&D), lisensi CC BY 4.0.
- **Mesin utama (pengukuran):** MariaDB 10.11.16 (XAMPP, Windows). Basis data bernama `gw_a`.
- **Mesin pembanding / pilihan akhir:** SQLite 3.x mode WAL (`06_sqlite.sql`).
- **Data yang dimuat:** 2.075.240 baris, hasil pemetaan (replay) ke 20 node dan interval 10 detik. Data 12 bulan di laporan adalah **ekstrapolasi**, bukan data asli.

## 2. Prasyarat

| Kebutuhan | Keterangan |
|---|---|
| MySQL 8 atau MariaDB 10.11+ | Diuji pada MariaDB 10.11.16. Hak `root` dibutuhkan untuk membuat role dan akun. |
| Klien `mysql` | Jalankan dengan opsi `--local-infile=1`. |
| `sqlite3` CLI 3.35+ | Untuk `06_sqlite.sql`. |
| Ruang disk | Sekitar 1 GB kosong (dataset 127 MB, tabel staging, tabel utama, indeks, berkas SQLite 183 MB). |
| Berkas dataset | **Tidak disertakan di zip** karena ±127 MB. Lihat bagian 3. |

## 3. Mengunduh dataset

1. Unduh dari: https://archive.ics.uci.edu/dataset/235/individual+household+electric+power+consumption
2. Ekstrak `household_power_consumption.txt` (pemisah titik koma, 2.075.260 baris termasuk header).
3. Letakkan di `data/household_power_consumption.txt` di dalam folder proyek ini.
4. **Sesuaikan path di `02_load.sql`** pada baris `LOAD DATA LOCAL INFILE '...'` agar menunjuk ke berkas tersebut. Gunakan garis miring `/` walau di Windows, misalnya `C:/proyek/data/household_power_consumption.txt`.
5. Aktifkan `local_infile` bila ditolak:

```sql
SET GLOBAL local_infile = 1;
```

Setelah dimuat, `SELECT COUNT(*) FROM stg_household;` harus bernilai **2.075.259** (sama dengan angka resmi UCI).

## 4. Urutan menjalankan

Jalankan dari folder proyek dengan akun `root`:

```bash
mysql -u root -p --local-infile=1 < 01_schema.sql
mysql -u root -p --local-infile=1 gw_a < 02_load.sql
mysql -u root -p gw_a < 03_workload.sql
mysql -u root -p gw_a < 03b_biaya_indeks.sql    # opsional, pengukuran biaya indeks
mysql -u root -p gw_a < 05_objects.sql
mysql -u root -p gw_a < 04_security.sql
sqlite3 gw_a.sqlite < 06_sqlite.sql
```

Atau dari prompt `mysql`: `SOURCE 01_schema.sql;` dan seterusnya.

> **Mengapa 05 sebelum 04:** `04_security.sql` memberi `GRANT EXECUTE` pada prosedur `ringkas_jam`, dan prosedur itu dibuat di `05_objects.sql`. Menjalankan 04 lebih dulu akan gagal.

| Berkas | Isi |
|---|---|
| `01_schema.sql` | Membuat basis data `gw_a`; DDL `node` dan `pembacaan` (PK, FK `fk_pemb_node`, constraint, mesin InnoDB); tabel staging `stg_household`. |
| `02_load.sql` | `LOAD DATA` ke staging (semua kolom VARCHAR agar `?` tidak hilang); mengisi 20 baris `node`; memetakan ke `pembacaan` dalam satu transaksi besar (bukan COMMIT per baris), dengan `waktu_baca = 2026-01-01 + titik × 10 detik`. Nilai `?` menjadi NULL lewat `CASE WHEN`. |
| `03_workload.sql` | Tiga query beban kerja Q1 (rentang waktu), Q2 (agregasi per node per jam), Q3 (anomali tegangan), masing-masing `EXPLAIN` sebelum dan sesudah indeks `idx_waktu` dan `idx_volt`. |
| `03b_biaya_indeks.sql` | Mengukur `data_length`, `index_length`, waktu muat, dan `Innodb_data_written` untuk konfigurasi K1 (PK saja), K2 (+`idx_waktu`), K3 (+`idx_volt`). |
| `04_security.sql` | `role_pencatat` (hanya INSERT pada `pembacaan` dan EXECUTE `ringkas_jam`), `role_dashboard` (hanya SELECT pada `node`, `ringkasan_jam`, `anomali_event`), akun `gw_pencatat` dan `gw_dashboard`. |
| `05_objects.sql` | Tabel `ringkasan_jam` dan `anomali_event`; prosedur `ringkas_jam`; trigger `trg_pembacaan_anomali` (AFTER INSERT, mencatat volt di luar 207–253 V). |
| `06_sqlite.sql` | Skema SQLite, `PRAGMA journal_mode=WAL`, `synchronous=FULL`, `page_size=4096`, pemuatan, dan pemeriksaan `integrity_check`. |

> **Catatan password:** ganti kata sandi akun di `04_security.sql` sebelum dipakai di luar uji. Kata sandi tidak boleh disimpan di repositori publik.

## 5. Perkiraan lama pemuatan

Diukur di laptop Windows (MariaDB 10.11.16, `innodb_buffer_pool_size` 64 MB):

| Langkah | Waktu |
|---|---|
| `LOAD DATA` ke `stg_household` (2.075.259 baris) | ±12–24 detik |
| Mengisi tabel `node` | ±1–2 detik |
| Memuat `pembacaan` (2.075.240 baris, satu transaksi) | ±11–20 detik |
| Total `02_load.sql` | ±25–50 detik (bergantung disk dan cache) |
| `CALL ringkas_jam` untuk seluruh 12 hari (5.780 baris) | ±2–3 detik |
| Pemuatan SQLite | ±20 detik |

## 6. Hasil yang diharapkan (untuk verifikasi)

Setelah menjalankan semua berkas, pemeriksaan berikut harus cocok dengan laporan:

```sql
SELECT COUNT(*) FROM stg_household;                          -- 2075259
SELECT COUNT(*) FROM pembacaan;                              -- 2075240
SELECT COUNT(*) FROM pembacaan WHERE gap IS NULL;            -- 25979
SELECT COUNT(*) FROM node;                                   -- 20
SELECT node_id, COUNT(*) FROM pembacaan GROUP BY node_id;    -- 20 baris, masing-masing 103762
SELECT MIN(waktu_baca), MAX(waktu_baca) FROM pembacaan;      -- 2026-01-01 00:00:00 s.d. 2026-01-13 00:13:30
SELECT COUNT(*) FROM anomali_event;                          -- 57
SELECT COUNT(*) FROM ringkasan_jam;                          -- 5780 (setelah ringkas_jam dijalankan untuk seluruh rentang)
```

Query rentang waktu Q1 (7.200 baris): sekitar 300 ms tanpa indeks, sekitar 13 ms dengan `idx_waktu`.

Uji hak akses: `gw_pencatat` yang menjalankan `SELECT` atau `DELETE` pada `pembacaan` mendapat `ERROR 1142`; `gw_dashboard` yang menjalankan `SELECT` pada `pembacaan` mendapat `ERROR 1142`.

## 7. Pemetaan dataset ke laju profil

- Baris per node = `FLOOR(2.075.259 / 20)` = 103.762; hanya baris dengan nomor ≤ 2.075.240 dimuat (19 baris sisa dibuang).
- `node_id = FLOOR((rn - 1) / 103762) + 1`
- `titik = (rn - 1) MOD 103762`
- `waktu_baca = 2026-01-01 00:00:00 + titik × 10 detik` (cap waktu asli dataset tidak dipakai).
- Hasil: 20 baris per tik × 8.640 tik per hari = 172.800 baris per hari, setara 12,01 hari data.
- Ke-20 node adalah hasil pemetaan dari **satu rumah**, bukan 20 sensor fisik.

## 8. Uji padam

Dijalankan manual, tidak ada di skrip otomatis:

1. Sisipkan Batch A (1.000 baris) lalu `COMMIT`.
2. `START TRANSACTION`, sisipkan Batch B (1.000 baris), **tanpa** `COMMIT`.
3. Matikan paksa proses (`taskkill /F /IM mysqld.exe`, atau `sqlite3.exe`).
4. Hidupkan ulang dan periksa jumlah baris. Hasil yang diharapkan: Batch A ada (1.000), Batch B tidak ada (0), `COUNT = 2.076.240`, SQLite `PRAGMA integrity_check` = `ok`.
5. Bersihkan data uji: `DELETE FROM pembacaan WHERE waktu_baca >= '2026-03-01';`

Batasan: uji ini mematikan proses, bukan mencabut daya fisik.

## 9. Sumber dan atribusi

- Hebrail, G., & Bérard, A. *Individual Household Electric Power Consumption* [Dataset]. UCI Machine Learning Repository. CC BY 4.0. Diunduh 9 Desember 2026.
- Profil gateway dan angka daya tahan sel adalah ketetapan fiktif untuk keperluan tugas.
- Repositori kode: https://github.com/puspitatiaradevi-bot/Project_BasisData_Kelompok1_New
