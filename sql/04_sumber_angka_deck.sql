-- =====================================================================
-- Bank Arunika: sumber setiap angka di deck presentasi
-- File: 04_sumber_angka_deck.sql
-- Database: PostgreSQL. Memakai tabel master dari 01_table_master.sql
-- dan view dari 03_dashboard_views.sql.
--
-- Cara pakai:
-- Setiap query diberi label slide dan angka yang dihasilkannya.
-- "Hasil yang diharapkan" = angka yang tertulis di deck, untuk mencocokkan.
-- Query yang sudah ada di 02_analysis_queries.sql cukup dirujuk.
--
-- Urutan:
--   Slide 2   Business Problem
--   Slide 3   Executive Summary (angkanya berasal dari slide 6-9)
--   Slide 5   Dashboard Portfolio
--   Slide 6   Dashboard Credit Quality
--   Slide 7   Dashboard Risk Drivers (termasuk uji validasi)
--   Slide 8   Dashboard Collection
--   Slide 9   Recommendation (dampak Rp1,9 miliar)
--   Slide 4   angka data quality ada di docs/data_quality_log.md
-- =====================================================================


-- =====================================================================
-- SLIDE 2. Business Problem
-- =====================================================================

-- S2.1 NPL gross per bulan
-- Hasil yang diharapkan: Des 2024 = 2,32 | Okt 2025 = 9,71 (puncak)
--                        Agu 2026 = 2,20 | Sep 2026 = 2,71
SELECT bulan, npl_persen
FROM mart.npl_bulanan
WHERE bulan IN ('2024-12-31', '2025-10-31', '2026-08-31', '2026-09-30')
ORDER BY bulan;

-- S2.2 Bulan dengan NPL di atas 5%: lihat Q3 di 02_analysis_queries.sql
-- Hasil yang diharapkan: 11 bulan, Jun 2025 - Apr 2026


-- =====================================================================
-- SLIDE 5. Dashboard Portfolio
-- =====================================================================

-- S5.1 Pencairan Jan-Jun per tahun dan pertumbuhannya
-- Hanya Jan-Jun, karena pencairan terakhir tercatat 9 Jul 2026.
-- Hasil yang diharapkan:
--   Total 2023 = 10,6 miliar, Total 2025 = 20,8 miliar ("hampir 2x lipat")
--   2026: Kredit Mikro + KUK = -18,5% | KTA = +11,6% | Total = -10,8%
WITH jan_jun AS (
  SELECT EXTRACT(YEAR FROM disbursement_date)::int AS tahun,
         CASE WHEN product ILIKE '%KTA%' THEN 'KTA' ELSE 'Kredit Mikro + KUK' END AS kelompok_produk,
         SUM(principal_amount) AS pencairan
  FROM mart.loans
  WHERE EXTRACT(MONTH FROM disbursement_date) <= 6
  GROUP BY 1, 2
  UNION ALL
  SELECT EXTRACT(YEAR FROM disbursement_date)::int,
         'Total',
         SUM(principal_amount)
  FROM mart.loans
  WHERE EXTRACT(MONTH FROM disbursement_date) <= 6
  GROUP BY 1
)
SELECT kelompok_produk,
       tahun,
       ROUND(pencairan / 1000000000, 1) AS pencairan_miliar,
       ROUND(100.0 * (pencairan / LAG(pencairan) OVER (PARTITION BY kelompok_produk ORDER BY tahun) - 1), 1) AS tumbuh_persen
FROM jan_jun
ORDER BY 1, 2;

-- S5.2 Outstanding (sisa pinjaman) per produk
-- Hasil yang diharapkan: Kredit Mikro Des 2025 = 15,2 miliar, Sep 2026 = 10,3 miliar
--                        Total Sep 2026 = 32,9 miliar
SELECT snapshot_date,
       COALESCE(product, 'Total') AS produk,
       ROUND(SUM(outstanding_principal) / 1000000000, 1) AS outstanding_miliar
FROM mart.loan_monthly_snapshot
WHERE snapshot_date IN ('2025-12-31', '2026-09-30')
  AND loan_status <> 'WRITE_OFF'
GROUP BY GROUPING SETS ((snapshot_date, product), (snapshot_date))
ORDER BY 1, 2;

-- S5.3 Komposisi channel pengajuan (2 desimal, sama dengan dashboard)
-- Hasil yang diharapkan: Mobile App 19,35 (2023) -> 43,45 (2026)
--                        Cabang 55,98 (2023) -> 37,77 (2026)
SELECT EXTRACT(YEAR FROM application_date) AS tahun,
       channel,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (PARTITION BY EXTRACT(YEAR FROM application_date)), 2) AS persen
FROM mart.loan_applications
GROUP BY 1, 2
ORDER BY 1, 2;


-- =====================================================================
-- SLIDE 6. Dashboard Credit Quality
-- =====================================================================

-- S6.1 Approval rate skor 550-649 dan NPL di MOB 6 per semester
-- Hasil yang diharapkan:
--   approval_rate_550_649 : 2024-S1 = 0,515 | 2024-S2 = 0,869 (saat program)
--   npl_mob6_rate         : 2024-S1 = 0,016 | 2024-S2 = 0,056 | 2025-S1 = 0,104
--                           2025-S2 = 0,023 | 2026-S1 = 0,011
SELECT semester, approval_rate_550_649, kredit_mob6, npl_mob6_rate
FROM mart.v_vintage_semester
ORDER BY semester;

-- S6.2 Nasib kredit NPL per Des 2025: lihat Q4 di 02_analysis_queries.sql
-- Hasil yang diharapkan: 105 kredit, Rp3,66 miliar (dashboard: Rp3,7 miliar),
--                        100% dihapus buku; tidak ada yang lunas atau kembali lancar

-- S6.3 Uji ketahanan: angkatan 2025-S1 tanpa kredit SO0402
-- Hasil yang diharapkan: semua 575 kredit = 10,4% | tanpa SO0402 496 kredit = 3,2%
SELECT COUNT(*)                                                   AS kredit_mob6,
       ROUND(100.0 * SUM(s.flag_npl) / COUNT(*), 1)               AS npl_mob6_semua,
       COUNT(*) FILTER (WHERE a.officer_id <> 'SO0402')           AS kredit_mob6_tanpa_so0402,
       ROUND(100.0 * SUM(s.flag_npl) FILTER (WHERE a.officer_id <> 'SO0402')
             / COUNT(*) FILTER (WHERE a.officer_id <> 'SO0402'), 1) AS npl_mob6_tanpa_so0402
FROM mart.loan_monthly_snapshot s
JOIN mart.loans l USING (loan_id)
JOIN mart.loan_applications a USING (application_id)
WHERE s.mob = 6
  AND EXTRACT(YEAR FROM s.vintage) = 2025
  AND EXTRACT(MONTH FROM s.vintage) <= 6;

-- S6.4 Kenapa NPL naik lagi dari Agu ke Sep 2026: pembilang dan penyebut
-- Hasil yang diharapkan: total_outstanding 35,23 miliar (Agu) -> 32,90 miliar (Sep)
SELECT bulan,
       total_outstanding,
       total_outstanding - LAG(total_outstanding) OVER (ORDER BY bulan) AS perubahan_total_outstanding,
       outstanding_npl,
       outstanding_npl - LAG(outstanding_npl) OVER (ORDER BY bulan) AS perubahan_outstanding_npl,
       npl_persen
FROM mart.npl_bulanan
WHERE bulan >= '2026-07-31'
ORDER BY bulan;

-- S6.5 Kredit yang baru masuk NPL dan yang dihapus buku di Sep 2026
-- Hasil yang diharapkan: 7 kredit baru masuk NPL (sekitar Rp196,7 juta),
--                        kredit dihapus buku Sep sekitar Rp80,1 juta
SELECT COUNT(*) FILTER (WHERE p.flag_npl = 0 AND s.flag_npl = 1
                          AND s.loan_status <> 'WRITE_OFF') AS kredit_baru_masuk_npl,
       SUM(s.outstanding_principal) FILTER (WHERE p.flag_npl = 0 AND s.flag_npl = 1
                          AND s.loan_status <> 'WRITE_OFF') AS outstanding_baru_masuk_npl,
       COUNT(*) FILTER (WHERE p.loan_status <> 'WRITE_OFF'
                          AND s.loan_status = 'WRITE_OFF') AS kredit_dihapus_buku_sep,
       SUM(p.outstanding_principal) FILTER (WHERE p.loan_status <> 'WRITE_OFF'
                          AND s.loan_status = 'WRITE_OFF') AS outstanding_dihapus_buku_sep
FROM mart.loan_monthly_snapshot s
JOIN mart.loan_monthly_snapshot p
  ON p.loan_id = s.loan_id
 AND p.snapshot_date = '2026-08-31'
WHERE s.snapshot_date = '2026-09-30';

-- S6.6 Angkatan dari kredit yang baru masuk NPL di Sep 2026
-- Hasil yang diharapkan: 2026-S1 = 6 kredit
SELECT EXTRACT(YEAR FROM l.disbursement_date)::int || '-S'
         || CASE WHEN EXTRACT(MONTH FROM l.disbursement_date) <= 6 THEN 1 ELSE 2 END AS angkatan,
       COUNT(*) AS kredit_baru_masuk_npl
FROM mart.loan_monthly_snapshot s
JOIN mart.loan_monthly_snapshot p
  ON p.loan_id = s.loan_id
 AND p.snapshot_date = '2026-08-31'
JOIN mart.loans l ON l.loan_id = s.loan_id
WHERE s.snapshot_date = '2026-09-30'
  AND p.flag_npl = 0
  AND s.flag_npl = 1
  AND s.loan_status <> 'WRITE_OFF'
GROUP BY 1
ORDER BY 1;

-- S6.7 Jumlah kredit yang cair di 2026 (pembanding "6 dari 588 kredit 2026")
-- Hasil yang diharapkan: 588 (cek kolom mana yang bernilai 588)
SELECT COUNT(*) FILTER (WHERE disbursement_date BETWEEN '2026-01-01' AND '2026-06-30') AS kredit_2026_s1,
       COUNT(*) FILTER (WHERE disbursement_date >= '2026-01-01')                     AS kredit_2026_semua
FROM mart.loans;


-- =====================================================================
-- SLIDE 7. Dashboard Risk Drivers
-- =====================================================================

-- S7.1 Ever-NPL rate per kelompok skor, dengan dan tanpa SO0402
-- Ever-NPL dihitung untuk kredit yang cair sampai 30 Sep 2025.
-- Hasil yang diharapkan:
--   550-649 = 13,9 (tanpa SO0402 12,5) | 650-749 = 7,1 | 750+ = 1,3 (tanpa SO0402 0,5)
--   Tidak diketahui = 8,9 | Total bank = 8,1
WITH dasar AS (
  SELECT l.loan_id,
         a.kelompok_skor,
         a.officer_id,
         l.pernah_npl
  FROM mart.loans l
  JOIN mart.loan_applications a ON a.application_id = l.application_id
  JOIN mart.customers c ON c.customer_id = l.customer_id
  WHERE l.disbursement_date <= '2025-09-30'
)
SELECT COALESCE(kelompok_skor, 'Total bank') AS segmen,
       COUNT(*) AS jumlah_kredit,
       ROUND(100.0 * SUM(pernah_npl) / COUNT(*), 1) AS persen_pernah_npl,
       ROUND(100.0 * SUM(pernah_npl) FILTER (WHERE officer_id <> 'SO0402')
             / NULLIF(COUNT(*) FILTER (WHERE officer_id <> 'SO0402'), 0), 1) AS persen_tanpa_so0402
FROM dasar
GROUP BY ROLLUP (kelompok_skor)
ORDER BY 1;

-- S7.2 Warung Sembako: semua kredit vs kredit yang diajukan saat program
-- Hasil yang diharapkan: semua = 3,5 | saat program (Jul-Des 2024) = 5,6
WITH dasar AS (
  SELECT a.application_date,
         c.business_sector,
         l.pernah_npl
  FROM mart.loans l
  JOIN mart.loan_applications a ON a.application_id = l.application_id
  JOIN mart.customers c ON c.customer_id = l.customer_id
  WHERE l.disbursement_date <= '2025-09-30'
)
SELECT COUNT(*) AS jumlah_kredit,
       ROUND(100.0 * SUM(pernah_npl) / COUNT(*), 1) AS persen_pernah_npl,
       COUNT(*) FILTER (WHERE application_date BETWEEN '2024-07-01' AND '2024-12-31') AS kredit_saat_program,
       ROUND(100.0 * SUM(pernah_npl) FILTER (WHERE application_date BETWEEN '2024-07-01' AND '2024-12-31')
             / NULLIF(COUNT(*) FILTER (WHERE application_date BETWEEN '2024-07-01' AND '2024-12-31'), 0), 1) AS persen_saat_program
FROM dasar
WHERE business_sector = 'Warung Sembako';

-- S7.3 FPD seluruh bank
-- Hasil yang diharapkan: 3.420 kredit, 72 FPD, 2,1%
SELECT COUNT(*) AS jumlah_kredit,
       SUM(flag_fpd) AS kredit_fpd,
       ROUND(100.0 * SUM(flag_fpd) / COUNT(*), 1) AS persen_fpd
FROM mart.loans;

-- S7.4 FPD per petugas: lihat Q8 di 02_analysis_queries.sql
-- Hasil yang diharapkan: SO0402 = 177 kredit, 36 FPD, 20,3%
--
-- S7.5 Kredit jalur Agen SO0402 Jan-Jun 2025: lihat Q8 detail di 02_analysis_queries.sql
-- Hasil yang diharapkan: 56 kredit, 34 FPD
-- 47% FPD bank = 34 / 72 (S7.3)

-- S7.6 Petugas dengan 3 FPD atau lebih dalam satu semester pencairan
-- Dasar ambang alarm ">= 3 FPD per semester per petugas".
-- Hanya kredit yang cicilan pertamanya sudah jatuh tempo per 30 Sep 2026.
-- Hasil yang diharapkan: hanya SO0402, semester 2025-S1, 35 FPD.
-- Hapus baris HAVING untuk melihat semua petugas: petugas lain maksimal 2 FPD per semester.
SELECT a.officer_id,
       EXTRACT(YEAR FROM l.disbursement_date)::int || '-S'
         || CASE WHEN EXTRACT(MONTH FROM l.disbursement_date) <= 6 THEN 1 ELSE 2 END AS semester,
       COUNT(*) AS jumlah_kredit,
       SUM(l.flag_fpd) AS kredit_fpd
FROM mart.loans l
JOIN mart.loan_applications a USING (application_id)
JOIN clean.repayments r
  ON r.loan_id = l.loan_id
 AND r.installment_no = 1
WHERE r.due_date <= '2026-09-30'
GROUP BY 1, 2
HAVING SUM(l.flag_fpd) >= 3
ORDER BY 4 DESC;

-- S7.7 Uji validasi: NPL Okt 2025 tanpa dua penyebab
-- Dua penyebab:
--   - kredit program : skor 550-649, diajukan Jul-Des 2024
--   - kredit SO0402  : jalur Agen, cair Jan-Jun 2025
-- Hasil yang diharapkan: npl_semua = 9,71 | npl_tanpa_2_penyebab = 3,14
--                        porsi_npl_dari_2_penyebab = 72,6 | jumlah_kredit_dikeluarkan = 233
WITH dikeluarkan AS (
  SELECT l.loan_id
  FROM mart.loans l
  JOIN mart.loan_applications a USING (application_id)
  WHERE (a.kelompok_skor = '2. 550-649'
         AND a.application_date BETWEEN '2024-07-01' AND '2024-12-31')
     OR (a.officer_id = 'SO0402'
         AND a.channel = 'Agen'
         AND l.disbursement_date BETWEEN '2025-01-01' AND '2025-06-30')
)
SELECT ROUND(100.0 * SUM(s.outstanding_principal * s.flag_npl)
             / SUM(s.outstanding_principal), 2) AS npl_semua,
       ROUND(100.0 * SUM(s.outstanding_principal * s.flag_npl) FILTER (WHERE d.loan_id IS NULL)
             / SUM(s.outstanding_principal) FILTER (WHERE d.loan_id IS NULL), 2) AS npl_tanpa_2_penyebab,
       ROUND(100.0 * SUM(s.outstanding_principal * s.flag_npl) FILTER (WHERE d.loan_id IS NOT NULL)
             / SUM(s.outstanding_principal * s.flag_npl), 1) AS porsi_npl_dari_2_penyebab,
       COUNT(*) FILTER (WHERE d.loan_id IS NOT NULL) AS jumlah_kredit_dikeluarkan
FROM mart.loan_monthly_snapshot s
LEFT JOIN dikeluarkan d ON d.loan_id = s.loan_id
WHERE s.snapshot_date = '2025-10-31'
  AND s.loan_status <> 'WRITE_OFF';


-- =====================================================================
-- SLIDE 8. Dashboard Collection
-- =====================================================================

-- S8.1 Collection rate dan cure rate per bulan: lihat mart.v_collection_bulanan
-- Hasil yang diharapkan: cure rate Jul 2025 = 0,516 (terendah), Sep 2026 = 0,770
--                        collection rate Nov 2025 = 0,774 (terendah), Sep 2026 = 0,810
SELECT bulan, collection_rate, cure_rate
FROM mart.v_collection_bulanan
WHERE bulan IN ('2025-07-31', '2025-11-30', '2026-09-30')
ORDER BY bulan;

-- S8.2 Rata-rata bulanan 2024 (pembanding)
-- Hasil yang diharapkan: cure rate = 72,7 | collection rate = sekitar 83
SELECT ROUND(100 * AVG(cure_rate), 1)       AS rata_cure_rate_2024,
       ROUND(100 * AVG(collection_rate), 1) AS rata_collection_rate_2024
FROM mart.v_collection_bulanan
WHERE bulan BETWEEN '2024-01-01' AND '2024-12-31';

-- S8.3 Cure rate dengan dan tanpa kredit SO0402
-- Rumus sama dengan mart.v_collection_bulanan.
-- Hasil yang diharapkan (baris Jul 2025): telat_bulan_lalu = 122, cure_rate_semua = 51,6
--                                         telat_bulan_lalu_tanpa_so0402 = 87, cure_rate_tanpa_so0402 = 69,0
WITH so0402 AS (
  SELECT l.loan_id
  FROM mart.loans l
  JOIN mart.loan_applications a USING (application_id)
  WHERE a.officer_id = 'SO0402'
)
SELECT s.snapshot_date AS bulan,
       COUNT(*) AS telat_bulan_lalu,
       ROUND(100.0 * COUNT(*) FILTER (WHERE s.dpd = 0) / COUNT(*), 1) AS cure_rate_semua,
       COUNT(*) FILTER (WHERE x.loan_id IS NULL) AS telat_bulan_lalu_tanpa_so0402,
       ROUND(100.0 * COUNT(*) FILTER (WHERE s.dpd = 0 AND x.loan_id IS NULL)
             / NULLIF(COUNT(*) FILTER (WHERE x.loan_id IS NULL), 0), 1) AS cure_rate_tanpa_so0402
FROM mart.loan_monthly_snapshot s
JOIN mart.loan_monthly_snapshot p
  ON p.loan_id = s.loan_id
 AND p.snapshot_date = (DATE_TRUNC('month', s.snapshot_date) - INTERVAL '1 day')::date
LEFT JOIN so0402 x ON x.loan_id = s.loan_id
WHERE p.dpd BETWEEN 1 AND 90
  AND s.snapshot_date >= '2024-01-31'
GROUP BY 1
ORDER BY 1;

-- S8.4 Cure rate per kelompok DPD bulan lalu (dasar batas DPD 30)
-- Hasil yang diharapkan: DPD 1-7 dan DPD 8-30 = 79,8 dan 82,7
--                        DPD 31-60 = 25,9 | DPD 61-90 = 9,8
SELECT CASE WHEN p.dpd BETWEEN 1 AND 7   THEN '1. DPD 1-7'
            WHEN p.dpd BETWEEN 8 AND 30  THEN '2. DPD 8-30'
            WHEN p.dpd BETWEEN 31 AND 60 THEN '3. DPD 31-60'
            ELSE '4. DPD 61-90' END AS dpd_bulan_lalu,
       COUNT(*) AS jumlah_kredit,
       ROUND(100.0 * COUNT(*) FILTER (WHERE s.dpd = 0) / COUNT(*), 1) AS cure_rate
FROM mart.loan_monthly_snapshot s
JOIN mart.loan_monthly_snapshot p
  ON p.loan_id = s.loan_id
 AND p.snapshot_date = (DATE_TRUNC('month', s.snapshot_date) - INTERVAL '1 day')::date
WHERE p.dpd BETWEEN 1 AND 90
GROUP BY 1
ORDER BY 1;

-- S8.5 Persen tepat waktu per channel bayar: lihat Q9b di 02_analysis_queries.sql
-- Hasil yang diharapkan: Mobile Banking 86,2 | Virtual Account 85,9 | Teller 85,6 | Auto Debit 85,2


-- =====================================================================
-- SLIDE 9. Recommendation: dampak sekitar Rp1,9 miliar
-- =====================================================================

-- S9.1 Rekomendasi 1 (jaga standar skor 550-649): +-Rp500 juta
-- 40,7% = (86,9 - 51,5) / 86,9 = bagian kredit program yang merupakan
-- tambahan akibat pelonggaran approval (angka dari S6.1).
-- Asumsi: write-off tersebar merata di semua kredit program.
-- Hasil yang diharapkan: write_off_kredit_program_juta = sekitar 1.232,2
--                        dampak_juta = sekitar 502 (ditulis +-Rp500 juta)
WITH kredit_program AS (
  SELECT l.loan_id
  FROM mart.loans l
  JOIN mart.loan_applications a USING (application_id)
  WHERE a.kelompok_skor = '2. 550-649'
    AND a.application_date BETWEEN '2024-07-01' AND '2024-12-31'
),
write_off AS (
  SELECT DISTINCT ON (loan_id) loan_id, outstanding_principal AS nilai_write_off
  FROM mart.loan_monthly_snapshot
  WHERE loan_status = 'WRITE_OFF'
  ORDER BY loan_id, snapshot_date
)
SELECT COUNT(*) AS kredit_program_dihapus_buku,
       ROUND(SUM(w.nilai_write_off) / 1000000, 1) AS write_off_kredit_program_juta,
       ROUND((86.9 - 51.5) / 86.9 * SUM(w.nilai_write_off) / 1000000) AS dampak_juta
FROM write_off w
JOIN kredit_program k USING (loan_id);

-- S9.2 Rekomendasi 2 (alarm FPD): kapan alarm berbunyi
-- Alarm = FPD ke-3 dari kredit SO0402 yang cair di 2025-S1,
-- dihitung dari tanggal jatuh tempo cicilan pertamanya.
-- Hasil yang diharapkan: 2025-02-28
SELECT r.due_date AS tanggal_alarm
FROM mart.loans l
JOIN mart.loan_applications a USING (application_id)
JOIN clean.repayments r
  ON r.loan_id = l.loan_id
 AND r.installment_no = 1
WHERE a.officer_id = 'SO0402'
  AND l.flag_fpd = 1
  AND l.disbursement_date BETWEEN '2025-01-01' AND '2025-06-30'
ORDER BY r.due_date
OFFSET 2 LIMIT 1;

-- S9.3 Rekomendasi 2: write-off yang terhindar setelah alarm,
--      sekaligus cek tidak ada kredit yang terhitung dua kali dengan S9.1
-- Hasil yang diharapkan: kredit_alarm_dihapus_buku = 32
--                        nilai_alarm = 1.364.168.804 (ditulis +-Rp1,36 miliar)
--                        kredit_dobel = 0, nilai_dobel = 0
-- Total dampak: sekitar Rp502 juta + Rp1.364 juta = sekitar Rp1,9 miliar
WITH kelompok AS (
  SELECT l.loan_id,
         (a.kelompok_skor = '2. 550-649'
          AND a.application_date BETWEEN '2024-07-01' AND '2024-12-31') AS kredit_program,
         (a.officer_id = 'SO0402' AND a.channel = 'Agen'
          AND l.disbursement_date > '2025-02-28') AS kredit_alarm
  FROM mart.loans l
  JOIN mart.loan_applications a USING (application_id)
),
write_off AS (
  SELECT DISTINCT ON (loan_id) loan_id, outstanding_principal AS nilai_write_off
  FROM mart.loan_monthly_snapshot
  WHERE loan_status = 'WRITE_OFF'
  ORDER BY loan_id, snapshot_date
)
SELECT COUNT(*) FILTER (WHERE k.kredit_alarm)                       AS kredit_alarm_dihapus_buku,
       SUM(w.nilai_write_off) FILTER (WHERE k.kredit_alarm)         AS nilai_alarm,
       COUNT(*) FILTER (WHERE k.kredit_program AND k.kredit_alarm)  AS kredit_dobel,
       COALESCE(SUM(w.nilai_write_off) FILTER (WHERE k.kredit_program AND k.kredit_alarm), 0) AS nilai_dobel
FROM write_off w
JOIN kelompok k USING (loan_id);

-- S9.4 Rekomendasi 3 (tagih sebelum DPD 30): batas bawah cure rate 72%
-- dari rata-rata cure rate 2024 (S8.2 = 72,7). Buktinya di S8.4.
