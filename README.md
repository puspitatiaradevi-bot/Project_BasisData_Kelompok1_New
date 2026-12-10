# Luaran 1: Berkas Basis Data
## Tugas Besar Perancang Penyimpanan Edge Gateway

**Kelompok:** 1
**Profil gateway:** A (Hemat)
**Dataset:** UCI Individual Household Electric Power Consumption
**Anggota:** 
"Tiara Puspita Devi"
"Muhammad Yazid Aqil Akhsani"
"Muhamad Aulia Urrahman"
"Zafan Ahmad Rau"
"Dimas Adi Saputra"
"Nevita Rahma Hidayati"

---

## 1. Versi perangkat lunak

| Komponen | Versi |
|---|---|
| Mesin basis data | MariaDB 10.11.16 (XAMPP, Windows 11) |
| Klien | `mysql` bawaan MariaDB 10.11.16 |

Skrip ini juga diuji pada MySQL 8.0 sebagai mesin alternatif.
Perintah `LOAD DATA LOCAL INFILE` dan `ANALYZE` yang dipakai di sini sama di kedua mesin.

---

## 2. Prasyarat

1. Jalankan servis MySQL/MariaDB (XAMPP Control Panel → Start pada MySQL).
2. Letakkan `household_power_consumption.txt` di folder `D:\tubes_basdat\data\`.
   Jika lokasinya berbeda, ubah path pada baris `LOAD DATA LOCAL INFILE` di `02_load.sql`.
3. Aktifkan pemuatan lokal di server (jalankan sekali di shell):
   ```sql
   SET GLOBAL local_infile = 1;
   ```
4. Masuk dari command line dengan opsi `--local-infile=1`:
   ```bash
   mysql --local-infile=1 -u root -p
   ```

---

## 3. Urutan menjalankan

Jalankan dari shell MariaDB, dengan urutan persis seperti ini:

```sql
SOURCE D:/tubes_basdat/sql/01_schema.sql;
SOURCE D:/tubes_basdat/sql/02_load.sql;
SOURCE D:/tubes_basdat/sql/03_workload.sql;
SOURCE D:/tubes_basdat/sql/04_security.sql;
SOURCE D:/tubes_basdat/sql/05_objects.sql;
SOURCE D:/tubes_basdat/sql/03b_biaya_indeks.sql;
```

| Berkas | Fungsi |
|---|---|
| `01_schema.sql` | Membuat database `gw_a` dan tabel `stg_household`, `node`, `pembacaan` |
| `02_load.sql` | Memuat CSV ke staging, mengisi `node` (20 baris), dan mengisi `pembacaan` (satu transaksi) |

Kedua skrip aman dijalankan ulang. Tabel lama dihapus atau dikosongkan terlebih dahulu.

---

## 4. Perkiraan lama pemuatan

Diukur pada laptop kelompok, MariaDB 10.11.16:

| Tahap | Waktu | Baris |
|---|---|---|
| Staging (`LOAD DATA`) | 11,64 detik | 2.075.259 |
| Tabel `node` | 1,44 detik | 20 |
| Tabel `pembacaan` | 11,27 detik | 2.075.240 |
| **Total** | **≈ 24,4 detik** | |

Waktu di komputer Anda bisa berbeda tergantung perangkat keras.

---

## 5. Hasil verifikasi yang diharapkan

Query verifikasi ada di akhir `02_load.sql`:

| Pemeriksaan | Nilai |
|---|---|
| Total baris `pembacaan` | 2.075.240 |
| Baris `gap IS NULL` | 25.979 |
| Jumlah node | 20 |
| `Warnings` pada pemuatan | 0 |

---

## 6. Keputusan penanganan data

- Dataset asli berisi 2.075.259 baris. **19 baris terakhir dibuang** agar tepat 20 × 103.762 baris.
- Setiap node menerima **blok baris berurutan** 103.762 baris, bukan baris acak.
- Waktu asli dataset **diganti** dengan waktu baru mulai `2026-01-01 00:00:00` dengan interval **10 detik** per pembacaan, sesuai profil gateway.
- Nilai `?` (baris tanpa pembacaan, 1,25%) disimpan sebagai **`NULL`**, bukan dibuang, agar celah data tetap terlihat.
- Data ini adalah **hasil pemetaan/penggandaan** dari satu rumah, bukan data asli 20 sensor, dan diberi label demikian di laporan.

---

## 7. Sumber dataset

- Judul: *Individual Household Electric Power Consumption*
- Penyedia: UCI Machine Learning Repository
- Lisensi: CC BY 4.0
- Tanggal unduh: 9 Desember 2026

---

## 8. Catatan

- Warning `1 warning` pada `DROP TABLE IF EXISTS` saat pertama kali dijalankan adalah normal (Note 1051, tabel memang belum ada).
- Jika muncul `The used command is not allowed with this MariaDB version`, periksa opsi `--local-infile=1` dan `SET GLOBAL local_infile = 1;`.
