# Bank Arunika Credit Risk Analysis 2023–2026

**PostgreSQL · SQL · Power BI · DAX** — studi kasus analisis risiko kredit dan penagihan untuk bank fiktif, data Jan 2023 – Sep 2026.

![Halaman Credit Quality di dashboard Power BI](images/02_credit_quality.png)

**File proyek:** [Deck presentasi (PDF)](deck/Bank_Arunika_Analisis_Risiko_Kredit.pdf) · [Dashboard (PDF)](dashboard/Bank_Arunika_Dashboard.pdf) · [Video demo dashboard (versi sebelum revisi)](https://youtu.be/yS0zZAaORUI) · [Tabel master (SQL)](sql/01_table_master.sql) · [Sumber angka deck (SQL)](sql/04_sumber_angka_deck.sql) · [Data quality log](docs/data_quality_log.md)

## Project Overview

Bank Arunika adalah bank fiktif dengan 3 produk kredit: Kredit Mikro, Kredit Usaha Kecil (KUK), dan KTA, dengan outstanding Rp32,9 miliar per Sep 2026.

Pada Jul–Des 2024, bank menjalankan Program Akselerasi UMKM untuk mengejar target pertumbuhan kredit. Setelah itu NPL gross naik dari **2,32%** (Des 2024) ke puncak **9,71%** (Okt 2025) dan bertahan di atas 5% selama 11 bulan. Per Sep 2026 NPL turun ke 2,71%. Direksi menganggap masalah selesai, tapi Head of Credit Risk belum yakin dan meminta jawaban untuk tiga pertanyaan:

1. Apa penyebab lonjakan NPL di 2025?
2. Apakah turunnya NPL di 2026 perbaikan kualitas kredit yang nyata?
3. Apa 3 perubahan kebijakan kredit dan penagihan untuk 2027?

Data diolah dengan SQL di PostgreSQL untuk membuat tabel master, lalu dianalisis dan divisualisasikan dalam dashboard Power BI 4 halaman. Hasilnya dirangkum dalam deck 11 slide untuk Head of Credit Risk.

## Executive Summary

- **Penyebab:** dua penyebab bertumpuk. Program Akselerasi UMKM menaikkan approval skor 550–649 dari 51,5% ke 86,9%, dan satu petugas kredit (SO0402) menyumbang 47% FPD bank. Tanpa keduanya, NPL puncak hanya **3,14%** (uji validasi).
- **Penurunan:** belum nyata. **100%** penurunan NPL di 2026 berasal dari hapus buku (write-off), bukan pembayaran. Kredit baru mulai membaik (1,1% NPL di MOB 6 untuk angkatan 2026-S1), tapi masih perlu dipantau.
- **Kebijakan 2027:** jaga standar skor 550–649 saat ada program, pasang alarm FPD per petugas (≥3 FPD per semester), dan tagih intensif sebelum DPD 30. Dua kebijakan pertama bisa menghindari write-off sekitar **Rp1,9 miliar**.

## Objectives

Tiga pertanyaan Head of Credit Risk dijawab lewat 10 pertanyaan bisnis dari brief:

1. Bagaimana pertumbuhan pencairan dan outstanding per produk?
2. Bagaimana komposisi channel pengajuan berubah?
3. Bagaimana tren NPL bulanan, dan bulan apa saja di atas 5%?
4. Berapa bagian penurunan NPL 2026 yang berasal dari hapus buku?
5. Angkatan kredit mana yang paling buruk, dan apa pembedanya?
6. Apa efek Program Akselerasi UMKM?
7. Segmen mana yang paling berisiko?
8. Adakah cabang, petugas, atau channel yang tidak wajar?
9. Bagaimana collection rate dan cure rate?
10. Tiga kebijakan apa yang perlu diubah di 2027?

Bonus: bagaimana performa sektor Warung Sembako?

## Hipotesis Awal

Hipotesis dibuat sebelum data disiapkan, lalu diuji dengan data.

| Hipotesis | Hasil setelah diuji |
| --- | --- |
| Lonjakan NPL karena kesalahan input data | **Tidak terbukti.** 34 temuan kualitas data dicatat dan ditangani, tapi lonjakan NPL tetap ada. |
| Lonjakan NPL karena manipulasi data | **Ada indikasi.** Satu petugas (SO0402) punya 34 FPD dari 56 kredit jalur Agen (Jan–Jun 2025). Ini perlu diaudit, bukan bukti kecurangan. |

**Temuan di luar dugaan:** program pelonggaran approval ikut memicu lonjakan NPL.

## Dataset

Data dari brief berisi 7 tabel, periode Jan 2023 – Sep 2026. Data bersifat fiktif untuk keperluan studi kasus, dan data mentah tidak disertakan di repository ini.

| Tabel | Satu baris = | Baris mentah | Setelah cleaning | Dipakai |
| --- | --- | --- | --- | --- |
| `customers` | satu nasabah (pemohon kredit) | 4.838 | 4.802 | Ya |
| `loan_applications` | satu pengajuan (disetujui, ditolak, atau batal) | 5.260 | 5.260 | Ya |
| `loans` | satu kredit yang cair | 3.430 | 3.420 | Ya |
| `repayments` | satu cicilan jatuh tempo | 52.832 | 52.634 | Ya |
| `loan_monthly_snapshot` | satu kredit di satu akhir bulan (sisa pokok, DPD, status) | 55.454 | 55.434 | Ya |
| `branches` | satu cabang | 8 | – | Tidak |
| `sales_officers` | satu petugas kredit | 24 | – | Tidak |

`branches` dan `sales_officers` hanya berisi nama dan lokasi. Kode cabang dan kode petugas sudah ada di tabel utama, jadi kedua tabel ini tidak diperlukan dalam analisis.

### Primary Keys

* `customers`: `customer_id`
* `loan_applications`: `application_id`
* `loans`: `loan_id`
* `repayments`: `payment_id` (satu cicilan unik = `loan_id` + `installment_no`)
* `loan_monthly_snapshot`: `loan_id` + `snapshot_date`

### Table Relationships

* `customers` → `loan_applications`: one-to-many (5.260 pengajuan dari 4.802 nasabah)
* `loan_applications` → `loans`: one-to-one, hanya untuk pengajuan yang disetujui (3.420 dari 5.260 pengajuan)
* `customers` → `loans`: one-to-many (3.420 kredit dari 3.186 nasabah)
* `loans` → `repayments`: one-to-many
* `loans` → `loan_monthly_snapshot`: one-to-many

### Table Master

Tabel master (schema `mart`) dibuat dari data yang sudah bersih dan ditambah kolom bantu, supaya pertanyaan bisnis bisa dijawab dengan query yang pendek. Rumus lengkapnya ada di [sql/01_table_master.sql](sql/01_table_master.sql).

| Tabel master | Kolom bantu | Rumus / arti |
| --- | --- | --- |
| `mart.loan_applications` | `kelompok_skor` | Skor kredit dikelompokkan: < 550, 550–649, 650–749, 750+, Tidak diketahui |
| | `flag_disetujui` | 1 jika status `APPROVED`, selain itu 0 |
| | `bulan_pengajuan` | Tanggal pengajuan dibulatkan ke awal bulan |
| `mart.loan_monthly_snapshot` | `kolektibilitas` | 1–5 berdasarkan DPD: 0 / 1–90 / 91–120 / 121–180 / > 180 hari |
| | `flag_npl` | 1 jika DPD > 90 hari (kolektibilitas 3–5) |
| | `vintage` | Bulan kredit cair (angkatan kredit) |
| | `mob` | Umur kredit dalam bulan sejak cair (month on book) |
| `mart.loans` | `flag_fpd` | 1 jika cicilan pertama tidak pernah dibayar |
| | `pernah_npl` | 1 jika kredit pernah NPL di salah satu bulan |
| | `dpd_terburuk` | DPD tertinggi sepanjang umur kredit |
| | `status_akhir` | Status di snapshot terakhir: `ACTIVE`, `CLOSED`, atau `WRITE_OFF` |
| `mart.npl_bulanan` | `npl_persen` | Outstanding NPL ÷ total outstanding × 100, tanpa kredit yang sudah dihapus buku |
| | `outstanding_write_off` | Sisa pokok kredit yang dihapus buku pada bulan itu |
| `mart.customers` | – | Salinan data nasabah yang sudah bersih |

Dua metrik yang membandingkan antarbulan dibuat sebagai SQL view di [sql/03_dashboard_views.sql](sql/03_dashboard_views.sql): `mart.v_vintage_semester` (NPL di MOB 6, approval rate, dan approval rate skor 550–649 per semester) dan `mart.v_collection_bulanan` (collection rate dan cure rate per bulan).

## Tools

* **PostgreSQL** — data cleaning, pembuatan tabel master, dan analisis dengan SQL (CTE, CASE WHEN, FILTER, ROLLUP, window function, dan view).
* **Power BI** — dashboard interaktif 4 halaman dengan measure DAX dan field parameter.
* **Excel** — data quality log.
* **GitHub** — dokumentasi dan penyimpanan kode SQL.

## Data Processing

Analisis dikerjakan dalam 5 langkah:

1. **Data Understanding:** memeriksa satu baris mewakili apa, primary key, dan hubungan antartabel.
2. **Data Cleaning:** 34 temuan kualitas data dicatat dan ditangani di schema `clean`.
3. **Data Preparation:** membuat tabel master (schema `mart`) dengan kolom bantu seperti flag NPL, flag FPD, MOB, dan angkatan.
4. **Data Analysis:** menjawab 10 pertanyaan bisnis dengan SQL, lalu menguji kesimpulannya dengan uji validasi dan uji ketahanan (hasil diulang tanpa petugas SO0402).
5. **Data Visualization:** dashboard Power BI 4 halaman. Metrik yang rumit (angkatan, collection rate, cure rate) dihitung di SQL view, metrik sederhana dengan measure DAX.

**Data processing workflow:**

```text
staging (7 tabel mentah)
   │   data cleaning: 34 temuan
   ▼
clean (5 tabel bersih)
   │   01_table_master.sql
   ▼
mart (tabel master)
   ├── 02_analysis_queries.sql   ──►  jawaban 10 pertanyaan bisnis
   ├── 03_dashboard_views.sql    ──►  v_vintage_semester, v_collection_bulanan
   └── 04_sumber_angka_deck.sql  ──►  sumber setiap angka di deck
                │
                ▼
        Power BI (4 halaman)
                │
                ▼
         Deck 11 slide
```

### Data Cleaning

Setiap masalah di data mentah dicatat di [data quality log](docs/data_quality_log.md): **34 temuan** di 5 tabel utama, masing-masing dengan contoh, jumlah baris, dan tindakannya.

| Kategori | Jumlah temuan | Contoh |
| --- | --- | --- |
| Duplikat | 3 | 10 kredit tercatat dua kali (3.430 → 3.420 baris); 198 cicilan tercatat ganda (*double posting*) |
| Penulisan | 9 | Channel ditulis "MobileApp", "agen", "cabang "; kota ditulis "Jaktim", "Kota Bandung" |
| Format | 4 | Penghasilan berbentuk teks "Rp 10.350.000"; suku bunga campur desimal (0.1604) dan persen (19.67) |
| Rentang | 9 | Nominal pengajuan dan sisa pokok bernilai negatif; skor kredit di luar 300–850; tahun pengajuan salah ketik jadi 2027 |
| Kosong | 9 | DPD kosong di 111 rapor bulanan dihitung ulang dari data cicilan; kolom yang memang wajar kosong dibiarkan |

Lima dari 34 temuan ternyata wajar setelah diperiksa (misalnya sektor usaha kosong karena nasabahnya karyawan), jadi dibiarkan apa adanya.

## Metric Definitions

| Metric | Definition |
| --- | --- |
| NPL Ratio (gross) | Outstanding kolektibilitas 3–5 (telat lebih dari 90 hari) dibagi total outstanding, tanpa kredit yang sudah dihapus buku. Dibandingkan dengan batas 5%. |
| NPL di MOB 6 | Persen kredit satu angkatan yang sudah NPL di umur 6 bulan, supaya angkatan dibandingkan di umur yang sama. Tidak terpengaruh hapus buku. |
| Ever-NPL rate | Persen kredit yang pernah menjadi NPL, untuk kredit yang cair sampai Sep 2025 (minimal 12 bulan riwayat). |
| FPD (first payment default) | Cicilan pertama tidak pernah dibayar. |
| MOB / vintage | Umur kredit dalam bulan sejak cair / semester saat kredit cair (contoh: 2025-S1 = Jan–Jun 2025). |
| Hapus buku (write-off) | Kredit macet dikeluarkan dari pembukuan. Di data ini terjadi sekitar DPD 330–360. |
| Collection rate | Persen cicilan jatuh tempo yang dibayar paling lambat di tanggal jatuh tempo. |
| Cure rate | Persen kredit yang telat 1–90 hari bulan lalu dan kembali lancar bulan ini. |

## Dashboard dan Key Findings

Dashboard Power BI 4 halaman. Susunan setiap halaman sama: card angka utama di atas, grafik bukti di tengah, dan Key Findings di kanan bawah.

▶ [Tonton demo dashboard interaktif di YouTube](https://youtu.be/yS0zZAaORUI) (versi sebelum revisi; teks Key Findings di bawah adalah versi terbaru).

### 1. Portfolio

![Halaman Portfolio](images/01_portfolio.png)

**Menjawab pertanyaan 1–2.**

**Key Metrics:** Total Disbursement, Outstanding, Active Loans, Mobile App Share, Disbursement by Product (Jan–Jun), Outstanding by Product, Application Channel Mix.

**Key Findings:**

1. **Tren pertumbuhan terhenti di 2026.** Pencairan Jan–Jun naik dari Rp10,6 miliar (2023) ke Rp20,8 miliar (2025). Pada Jan–Jun 2026, Kredit Mikro dan KUK turun 18,5% dibanding Jan–Jun 2025. Hanya KTA yang tumbuh (+11,6%).
2. **Kredit Mikro turun dari terbesar menjadi terkecil.** Sisa pinjamannya (outstanding) turun dari Rp15,2 miliar (Des 2025) ke Rp10,3 miliar (Sep 2026).
3. **Mayoritas pengajuan kini lewat aplikasi.** Porsi Mobile App naik dari 19,35% (2023) ke 43,45% (Jan–Jun 2026) dan menyalip Cabang (55,98% → 37,77%).

Pencairan dibandingkan per Jan–Jun setiap tahun karena pencairan terakhir tercatat 9 Jul 2026.

### 2. Credit Quality

![Halaman Credit Quality](images/02_credit_quality.png)

**Menjawab pertanyaan 3–6.**

**Key Metrics:** NPL Ratio, Peak NPL, Months Above 5%, Write-offs 2026, NPL Ratio and Write-offs by Month, NPL at MOB 6 vs Approval Rate (Score 550–649).

**Key Findings:**

1. **NPL di atas 5% selama 11 bulan.** NPL naik dari 2,32% (Des 2024) ke puncak 9,71% (Okt 2025), turun ke 2,20% (Agu 2026), lalu naik lagi ke 2,71% (Sep 2026).
2. **Dua angkatan kredit memicu lonjakan.** Saat program (2024-S2), approval skor 550–649 naik dari 51,5% ke 86,9%, dan NPL di MOB 6 ikut naik dari 1,6% (2024-S1) ke 5,6%. Angkatan 2025-S1 naik lagi ke 10,4%, dipicu satu petugas SO0402 (tanpa SO0402: 3,2%).
3. **Penurunan berasal dari hapus buku, bukan pembayaran.** 105 kredit NPL di akhir 2025 (Rp3,66 miliar, dibulatkan Rp3,7 miliar di dashboard) dihapus buku sepanjang 2026; tidak ada yang lunas atau kembali lancar.
4. **Kredit baru mulai membaik, tapi perlu dipantau.** NPL di MOB 6 turun dari 10,4% (2025-S1) ke 2,3% (2025-S2), lalu 1,1% (2026-S1). NPL Ratio naik lagi di Sep 2026, terutama karena 6 kredit angkatan 2026-S1 baru masuk NPL (6 dari 588 kredit 2026).

Kenapa NPL Ratio naik di Sep 2026: kredit yang baru masuk NPL (sekitar Rp196,7 juta) lebih besar dari kredit NPL yang dihapus buku (sekitar Rp80,1 juta), sementara total pinjaman turun dari Rp35,23 miliar ke Rp32,90 miliar. Penyebab utamanya kredit yang baru masuk NPL.

### 3. Risk Drivers

![Halaman Risk Drivers](images/03_risk_drivers.png)

**Menjawab pertanyaan 7, 8, dan bonus.**

**Key Metrics:** Ever-NPL Rate, Score 550–649, Warung Sembako, SO0402 FPD Rate, Ever-NPL Rate by Segment (bisa diganti: Credit Score, Product, Channel), Ever-NPL Rate by Sector, Top 10 FPD Rate by Officer.

**Key Findings:**

1. **Skor kredit pembeda risiko terkuat.** Skor 550–649: 13,9% pernah NPL vs 1,3% untuk skor 750+ (tanpa SO0402: 12,5% vs 0,5%).
2. **Dua penyebab menjelaskan 72,6% kredit macet.** Tanpa 233 kredit dari keduanya (skor 550–649 saat program dan Agen SO0402 Jan–Jun 2025), NPL Ratio Okt 2025 turun dari 9,71% ke 3,14%.
3. **SO0402 menunjukkan pola tidak wajar.** Dari 56 kredit Agen-nya (Jan–Jun 2025), 34 gagal bayar cicilan pertama, setara 47% FPD bank (34 ÷ 72). Dari semua jalurnya, ia punya 35 FPD di 2025-S1; petugas lain maksimal 2 per semester, jadi ambang ≥3 FPD hanya menangkap SO0402. Perlu audit, bukan bukti kecurangan.
4. **Warung Sembako sektor paling aman.** 3,5% pernah NPL (rata-rata bank 8,1%); saat program 5,6%.

Kelompok "Unknown" di chart skor berisi skor kosong atau skor di luar rentang 300–850. Fashion adalah sektor paling berisiko (18,8%), tapi turun ke 10,0% tanpa SO0402. Jalur Agen (15,6%) dan Kredit Mikro (9,2%) juga paling berisiko di kelompoknya. DBR (rasio cicilan terhadap penghasilan) tidak membedakan risiko (7,4–8,5%).

### 4. Collection

![Halaman Collection](images/04_collection.png)

**Menjawab pertanyaan 9.**

**Key Metrics:** Collection Rate, Cure Rate, Best Channel, Lowest Channel, Collection Rate and Cure Rate by Month, On-time Payment Rate by Channel.

**Key Findings:**

1. **Pembayaran tepat waktu sempat turun, lalu pulih sebagian.** Turun dari sekitar 83% di 2024 ke 77,4% (Nov 2025), lalu kembali ke 81,0% (Sep 2026).
2. **Cure rate Jul 2025 turun ke 51,6% karena kredit SO0402.** Jika kredit SO0402 tidak dihitung, cure rate menjadi 69,0%, hampir sama dengan rata-rata 2024 (72,7%).
3. **Channel pembayaran bukan masalahnya.** Keempat channel membayar tepat waktu 85–86% (Mobile Banking 86,2%, Auto Debit 85,2%).
4. **Lewat 30 hari, peluang kembali lancar anjlok.** Kredit telat sampai 30 hari: 79,8–82,7% kembali lancar; 31–60 hari: 25,9%; 61–90 hari: 9,8%.

## Uji Validasi dan Uji Ketahanan

**Uji validasi.** Kalau 233 kredit dari dua penyebab dikeluarkan, NPL Okt 2025 turun dari 9,71% ke **3,14%**. Dua penyebab ini menyumbang 72,6% outstanding NPL di puncak. NPL tidak turun persis 72,6% karena kredit yang dikeluarkan juga mengurangi total pinjaman (penyebut).

**Uji ketahanan.** Hasil utama diulang tanpa kredit SO0402, supaya kesimpulan tidak hanya bergantung pada satu petugas:

| Hasil | Semua kredit | Tanpa SO0402 |
| --- | --- | --- |
| Ever-NPL skor 550–649 vs 750+ | 13,9% vs 1,3% | 12,5% vs 0,5% |
| NPL di MOB 6 angkatan 2025-S1 | 10,4% | 3,2% |
| Cure rate Jul 2025 | 51,6% | 69,0% |

Skor kredit tetap pembeda risiko walaupun SO0402 dikeluarkan. Sebaliknya, memburuknya angkatan 2025-S1 dan anjloknya cure rate sebagian besar berasal dari kredit SO0402.

## Insight dan Rekomendasi

| Insight | Rekomendasi untuk 2027 | Perkiraan dampak |
| --- | --- | --- |
| **Program meloloskan pemohon berisiko.** Approval skor 550–649 naik dari 51,5% ke 86,9%, padahal skor adalah pembeda risiko terkuat. | **Jaga standar skor 550–649.** Program boleh jalan, tapi standar approval skor 550–649 tidak diturunkan. Ukur: NPL di MOB 6 angkatan skor 550–649. | **±Rp500 juta** write-off terhindar: 40,7% kredit program adalah tambahan akibat pelonggaran ((86,9 − 51,5) ÷ 86,9), dikali write-off kredit program Rp1,23 miliar. |
| **Satu petugas punya pola FPD tidak wajar.** SO0402 punya 35 FPD di 2025-S1, sedangkan petugas lain maksimal 2 FPD per semester. | **Alarm FPD per petugas.** Tahan pengajuan jika seorang petugas punya 3 FPD atau lebih dalam satu semester. Ukur: jumlah FPD per petugas per semester. | **±Rp1,36 miliar** write-off terhindar: alarm berbunyi 28 Feb 2025; 32 kredit Agen SO0402 yang cair setelahnya dihapus buku senilai Rp1,36 miliar. |
| **Peluang kembali lancar anjlok setelah 30 hari.** Telat sampai 30 hari: 79,8–82,7% kembali lancar; telat 31–60 hari tinggal 25,9%. | **Tagih intensif sebelum DPD 30.** Ukur: cure rate bulanan. | **≥72%** batas bawah cure rate (rata-rata cure rate 2024: 72,7%). |

Dua rekomendasi pertama bisa menghindari sekitar **Rp1,9 miliar** write-off. Sudah dicek: tidak ada kredit yang terhitung di kedua rekomendasi sekaligus.

## Limitations

- Bank Arunika adalah bank fiktif; datanya adalah dataset studi kasus, bukan data bank sungguhan.
- Temuan SO0402 adalah indikasi dari pola data, bukan bukti kecurangan.
- Sebagian angkatan 2026-S1 belum mencapai MOB 6, jadi "mulai membaik" masih indikasi awal.
- Dampak ±Rp1,9 miliar adalah perkiraan dari write-off sampai Sep 2026. Rekomendasi 1 memakai asumsi write-off tersebar merata di semua kredit program.
- Ambang ≥3 FPD dan batas DPD 30 diambil dari pola data ini, dan perlu diuji dengan data baru.
- Batas 5% dari OJK berlaku untuk NPL net. Data tidak punya CKPN, jadi yang dipakai NPL gross, yang selalu sama atau lebih tinggi dari NPL net.
- Hapus buku di data ini terjadi sekitar DPD 330–360. Ini pola yang terlihat di data, bukan aturan tertulis.
- Nasabah dengan kota "Tangerang Kota" (20 orang) digabung ke Tangerang, karena hanya ada satu cabang Tangerang.
- DPD yang kosong (111 rapor bulanan) dihitung ulang dari data cicilan; rumusnya cocok 99,99% dengan DPD yang tersedia.
- 10 kredit tercatat cair 3–19 hari sebelum tanggal keputusan; dibiarkan karena tidak diketahui tanggal mana yang benar.
- 147 rapor bulanan hilang di tengah riwayat kredit (kurang dari 0,3%); tidak diisi supaya tidak mengarang sisa pokok dan DPD.
- Snapshot terakhir 30 Sep 2026, pencairan terakhir 9 Jul 2026, dan pengajuan terakhir 30 Jun 2026.

## Next Steps

1. Terapkan pendekatan yang sama pada data asli.
2. Serahkan temuan SO0402 ke audit internal untuk diverifikasi.
3. Pantau angkatan 2026-S1 sampai semua kreditnya mencapai MOB 6.
4. Uji coba kebijakan di beberapa cabang dulu sebelum diterapkan ke semua cabang.

## Sumber Angka

Setiap angka di deck bisa ditelusuri ke query. Kode query (misalnya S6.3) merujuk ke [sql/04_sumber_angka_deck.sql](sql/04_sumber_angka_deck.sql); Q merujuk ke [sql/02_analysis_queries.sql](sql/02_analysis_queries.sql).

| Angka di deck | Slide | Query |
| --- | --- | --- |
| NPL 2,32% (Des 2024), 9,71% (Okt 2025), 2,20% (Agu 2026), 2,71% (Sep 2026) | 2, 6 | S2.1 |
| 11 bulan di atas 5% (Jun 2025 – Apr 2026) | 6 | Q3 |
| 34 masalah data, 198 cicilan ganda, 8 tanggal tahun 2027, penghasilan berbentuk teks | 4 | [data quality log](docs/data_quality_log.md) |
| Pencairan Jan–Jun Rp10,6 → Rp20,8 miliar; Kredit Mikro + KUK −18,5%; KTA +11,6% | 5 | S5.1 |
| Outstanding Kredit Mikro Rp15,2 → Rp10,3 miliar | 5 | S5.2 |
| Mobile App 19,35% → 43,45%; Cabang 55,98% → 37,77% | 5 | S5.3 |
| Approval skor 550–649 51,5% → 86,9% | 3, 6, 9 | S6.1, Q6 |
| NPL di MOB 6: 1,6%, 5,6%, 10,4%, 2,3%, 1,1% | 3, 6 | S6.1 |
| 105 kredit NPL akhir 2025 (Rp3,7 miliar) dihapus buku, 100% penurunan | 3, 6 | Q4 |
| 6 kredit 2026-S1 baru masuk NPL di Sep 2026, dari 588 kredit 2026 | 6 | S6.5, S6.6, S6.7 |
| Ever-NPL 13,9% vs 1,3% (tanpa SO0402 12,5% vs 0,5%), rata-rata bank 8,1% | 7 | S7.1 |
| Warung Sembako 3,5%; saat program 5,6% | 7 | S7.2 |
| FPD bank 2,1% (72 dari 3.420 kredit) | 7 | S7.3 |
| FPD SO0402 20,3% | 7 | Q8 |
| 56 kredit Agen SO0402, 34 FPD; 47% FPD bank (34 ÷ 72) | 3, 7 | Q8 detail, S7.3 |
| 35 FPD SO0402 di 2025-S1; ambang ≥3 FPD hanya menangkap SO0402 | 7, 9 | S7.6 |
| Uji validasi: 233 kredit, 9,71% → 3,14%, 72,6% | 3, 7 | S7.7 |
| Cure rate 51,6% (Jul 2025), 77,0% (Sep 2026); collection rate 77,4% (Nov 2025), 81,0% (Sep 2026) | 8 | S8.1 |
| Rata-rata 2024: cure rate 72,7%, collection rate sekitar 83% | 8, 9 | S8.2 |
| Cure rate tanpa SO0402 69,0% | 8 | S8.3 |
| Telat ≤30 hari 79,8–82,7% kembali lancar; 31–60 hari 25,9%; 61–90 hari 9,8% | 8, 9 | S8.4 |
| Channel bayar 85,2–86,2% | 8 | Q9b |
| ±Rp500 juta (40,7% × Rp1,23 miliar) | 9 | S9.1 |
| Alarm 28 Feb 2025 | 9 | S9.2 |
| ±Rp1,36 miliar (32 kredit); tidak ada dobel hitung; total ≈ Rp1,9 miliar | 3, 9 | S9.3 |

## Repository Structure

```text
bank-arunika-credit-risk/
├── README.md
├── sql/
│   ├── 01_table_master.sql          membuat tabel master (schema mart) dan kolom bantunya
│   ├── 02_analysis_queries.sql      query untuk 10 pertanyaan bisnis
│   ├── 03_dashboard_views.sql       view yang dipakai dashboard
│   └── 04_sumber_angka_deck.sql     sumber setiap angka di deck, per slide
├── docs/
│   ├── data_quality_log.md          34 temuan kualitas data dan tindakannya
│   └── data_quality_log.xlsx
├── dashboard/
│   └── Bank_Arunika_Dashboard.pdf   4 halaman dashboard Power BI
├── deck/
│   └── Bank_Arunika_Analisis_Risiko_Kredit.pdf
└── images/                          screenshot dashboard
```

## Learning Outcomes

Melalui project ini, saya mempraktikkan beberapa tahapan Data Analytics:

* Memahami struktur data, primary key, dan relasi antartabel.
* Mencatat dan menangani masalah kualitas data secara terdokumentasi.
* Membuat tabel master dengan kolom bantu untuk analisis risiko kredit.
* Menghitung dan menginterpretasikan metrik perbankan (NPL, vintage, FPD, collection rate, cure rate).
* Menguji hipotesis dan kesimpulan dengan uji validasi dan uji ketahanan.
* Menerjemahkan temuan menjadi rekomendasi kebijakan dengan perkiraan dampak.
* Memastikan setiap angka bisa ditelusuri ke query sumbernya, setelah menerima feedback dari mentor.
* Menyajikan hasil analisis melalui dashboard interaktif dan deck presentasi.

## Author

**Erick Roser Pranata**

Aspiring Data Analyst · [LinkedIn](https://www.linkedin.com/in/erickroserpranata)

**Tools:** PostgreSQL · Power BI · Excel
