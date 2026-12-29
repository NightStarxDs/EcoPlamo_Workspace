<?php

namespace App\Http\Controllers;

use App\Models\KategoriSampah;
use App\Models\Pencairan;
use App\Models\Pengurus;
use App\Models\Setoran;
use App\Models\VerifikasiLaporan;
use App\Models\Warga;
use App\Services\SimpleXlsxExport;
use Carbon\Carbon;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\URL;

class DlhController extends Controller
{
    /**
     * Mengambil data agregat kawasan per periode untuk dashboard DLH.
     * Mendukung parameter query opsional: ?bulan=1..12&tahun=2026
     */
    public function dashboard(Request $request)
    {
        $user = $request->user();
        $dlh = $user->dlh;

        $bulan = $request->filled('bulan') ? (int) $request->bulan : (int) Carbon::now()->month;
        $tahun = $request->filled('tahun') ? (int) $request->tahun : (int) Carbon::now()->year;
        $semuaPeriode = $request->boolean('semua_periode', false);

        $data = $this->buildAgregatData($bulan, $tahun, $semuaPeriode);

        return response()->json([
            'success' => true,
            'data' => [
                'user' => [
                    'nama_lengkap' => $user->nama_lengkap,
                    'nip_pegawai' => $dlh ? $dlh->nip_pegawai : '-',
                ],
                ...$data,
            ],
        ]);
    }

    /**
     * Mengambil daftar riwayat verifikasi laporan bulanan bank sampah oleh DLH.
     */
    public function verifikasiList(Request $request)
    {
        $verifikasis = VerifikasiLaporan::orderByDesc('tahun')
            ->orderByDesc('bulan')
            ->limit(200)
            ->get()
            ->map(function ($v) {
                return [
                    'id_verifikasi' => $v->id_verifikasi,
                    'bulan' => $v->bulan,
                    'tahun' => $v->tahun,
                    'periode' => Carbon::createFromDate($v->tahun, $v->bulan, 1)->translatedFormat('F Y'),
                    'nip_pegawai' => $v->nip_pegawai,
                    'status' => $v->status,
                    'total_volume_kg' => (float) $v->total_volume_kg,
                    'total_insentif_rp' => (float) $v->total_insentif_rp,
                    'catatan' => $v->catatan,
                    'tanggal_verifikasi' => $v->tanggal_verifikasi
                        ? Carbon::parse($v->tanggal_verifikasi)->translatedFormat('d M Y, H:i')
                        : null,
                ];
            });

        return response()->json([
            'success' => true,
            'data' => $verifikasis,
        ]);
    }

    /**
     * Menyimpan atau mengonfirmasi verifikasi laporan bulanan oleh pegawai DLH.
     * Menandai bahwa sampah fisik telah diterima DLH dan dana tunai telah diserahkan ke pengurus.
     */
    public function simpanVerifikasi(Request $request)
    {
        $user = $request->user();
        $dlh = $user->dlh;

        if (!$dlh) {
            return response()->json([
                'success' => false,
                'message' => 'Hanya petugas DLH yang memiliki akses verifikasi.',
            ], 403);
        }

        $request->validate([
            'bulan' => 'required|integer|between:1,12',
            'tahun' => 'required|integer|min:2020',
            'status' => 'required|in:menunggu,diverifikasi,ditolak',
            'catatan' => 'nullable|string|max:500',
        ]);

        $bulan = (int) $request->bulan;
        $tahun = (int) $request->tahun;

        $totalVolume = $verifikasiVolume = (float) Setoran::where('status', 'disetujui')
            ->whereMonth('tanggal', $bulan)
            ->whereYear('tanggal', $tahun)
            ->sum('total_berat_kg');

        $totalNilaiKonversi = (float) Setoran::where('status', 'disetujui')
            ->whereMonth('tanggal', $bulan)
            ->whereYear('tanggal', $tahun)
            ->sum('total_nilai_rp');

        $existing = VerifikasiLaporan::where('bulan', $bulan)->where('tahun', $tahun)->first();
        if (!$existing) {
            return response()->json([
                'success' => false,
                'message' => 'Laporan periode ini belum dikirim oleh pengurus posko.',
            ], 422);
        }
        if ($existing->status === 'diverifikasi') {
            return response()->json([
                'success' => false,
                'message' => 'Laporan periode ini sudah diverifikasi dan tidak dapat diubah lagi.',
            ], 422);
        }
        if ($existing && $existing->total_volume_kg > 0) {
            $totalVolume = (float) $existing->total_volume_kg;
        }
        if ($existing && $existing->total_insentif_rp > 0) {
            $totalNilaiKonversi = (float) $existing->total_insentif_rp;
        }

        $verifikasi = VerifikasiLaporan::updateOrCreate(
            [
                'bulan' => $bulan,
                'tahun' => $tahun,
            ],
            [
                'id_dlh' => $user->id_pengguna,
                'nip_pegawai' => $dlh->nip_pegawai ?? '-',
                'status' => $request->status,
                'total_volume_kg' => $totalVolume,
                'total_insentif_rp' => $totalNilaiKonversi,
                'catatan' => $request->filled('catatan')
                    ? trim((string) $request->catatan)
                    : ($request->status === 'menunggu'
                        ? ($existing?->catatan ?? 'Laporan diajukan oleh pengurus posko untuk pemeriksaan DLH.')
                        : ($request->status === 'ditolak'
                            ? 'Perlu penyesuaian data laporan oleh pengurus posko.'
                            : 'Sampah fisik diterima DLH dan dana tunai telah diserahkan kepada pengurus.')),
                'tanggal_verifikasi' => $request->status === 'diverifikasi' ? Carbon::now() : null,
            ]
        );

        $periodeLabel = Carbon::createFromDate($tahun, $bulan, 1)->translatedFormat('F Y');

        return response()->json([
            'success' => true,
            'message' => $request->status === 'diverifikasi'
                ? "Laporan periode {$periodeLabel} berhasil diverifikasi."
                : ($request->status === 'ditolak'
                    ? "Permintaan revisi untuk periode {$periodeLabel} telah dikirim ke pengurus."
                    : "Status laporan periode {$periodeLabel} diperbarui menjadi {$request->status}."),
            'data' => [
                'id_verifikasi' => $verifikasi->id_verifikasi,
                'bulan' => $verifikasi->bulan,
                'tahun' => $verifikasi->tahun,
                'periode' => $periodeLabel,
                'nip_pegawai' => $verifikasi->nip_pegawai,
                'status' => $verifikasi->status,
                'total_volume_kg' => (float) $verifikasi->total_volume_kg,
                'total_insentif_rp' => (float) $verifikasi->total_insentif_rp,
                'catatan' => $verifikasi->catatan,
                'tanggal_verifikasi' => $verifikasi->tanggal_verifikasi
                    ? Carbon::parse($verifikasi->tanggal_verifikasi)->translatedFormat('d M Y, H:i')
                    : null,
            ],
        ]);
    }

    /**
     * Ekspor Rekapitulasi Audit Dinas dalam format Excel (.xlsx) asli.
     * Mendukung autentikasi Bearer header atau query ?token=... untuk unduhan langsung.
     */
    public function exportExcel(Request $request)
    {
        $user = $this->resolveExportUser($request);
        if (!$user || $user->role !== 'dlh') {
            return response()->json(['success' => false, 'message' => 'Akses ditolak. Khusus petugas DLH.'], 403);
        }

        $bulan = $request->filled('bulan') ? (int) $request->bulan : (int) Carbon::now()->month;
        $tahun = $request->filled('tahun') ? (int) $request->tahun : (int) Carbon::now()->year;
        $semuaPeriode = $request->boolean('semua_periode', false);

        $data = $this->buildAgregatData($bulan, $tahun, $semuaPeriode);
        $filename = 'rekap-dlh-ecoplamo-' . ($semuaPeriode ? 'semua-periode' : "{$tahun}-" . str_pad((string) $bulan, 2, '0', STR_PAD_LEFT)) . '.xlsx';

        $ver = $data['verifikasi_periode'];
        $nipVer = (string) ($ver['nip_pegawai'] ?? ($user->dlh->nip_pegawai ?? '-'));
        $xlsxPath = SimpleXlsxExport::generateDlhReport($data, $user->nama_lengkap, $nipVer);

        return response()->download($xlsxPath, $filename, [
            'Content-Type' => 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
            'Cache-Control' => 'no-store, no-cache',
        ])->deleteFileAfterSend(true);
    }

    /**
     * Buat signed URL unduhan sementara (10 menit) untuk export DLH,
     * sehingga token Sanctum tidak lagi dibawa di query string.
     * GET /api/dlh/export-url?type=excel|berita-acara&bulan=&tahun=&semua_periode=
     */
    public function exportUrl(Request $request)
    {
        $routeName = match ($request->query('type')) {
            'excel' => 'export.dlh.excel',
            'berita-acara' => 'export.dlh.berita-acara',
            default => null,
        };
        if (!$routeName) {
            return response()->json([
                'success' => false,
                'message' => 'Tipe export tidak dikenal.',
            ], 422);
        }

        $params = array_filter([
            'u' => $request->user()->id_pengguna,
            'bulan' => $request->query('bulan'),
            'tahun' => $request->query('tahun'),
            'semua_periode' => $request->query('semua_periode'),
        ], fn ($v) => $v !== null && $v !== '');

        return response()->json([
            'success' => true,
            'data' => [
                'url' => URL::temporarySignedRoute($routeName, now()->addMinutes(10), $params),
            ],
        ]);
    }

    /**
     * Ekspor Berita Acara Serah Terima Sampah & Dana Tunai (siap cetak / simpan PDF A4).
     */
    public function exportBeritaAcara(Request $request)
    {
        $user = $this->resolveExportUser($request);
        if (!$user || $user->role !== 'dlh') {
            return response('Akses ditolak. Khusus petugas DLH.', 403);
        }

        $bulan = $request->filled('bulan') ? (int) $request->bulan : (int) Carbon::now()->month;
        $tahun = $request->filled('tahun') ? (int) $request->tahun : (int) Carbon::now()->year;
        $semuaPeriode = $request->boolean('semua_periode', false);

        $data = $this->buildAgregatData($bulan, $tahun, $semuaPeriode);
        $ov = $data['overview'];
        $ver = $data['verifikasi_periode'];
        $periodeLabel = htmlspecialchars($data['periode']['label']);

        $pengurus = Pengurus::with('user')
            ->orderByRaw("CASE WHEN LOWER(jabatan) LIKE '%ketua%' THEN 0 ELSE 1 END")
            ->orderBy('id_pengguna')
            ->first();
        $namaPengurus = htmlspecialchars($pengurus?->user?->nama_lengkap ?? 'Ketua Posko BSU');
        $jabatanPengurus = htmlspecialchars($pengurus?->jabatan ?? 'Pengurus Bank Sampah Unit');
        $namaDlh = htmlspecialchars($user->nama_lengkap);
        $nipDlh = htmlspecialchars($user->dlh?->nip_pegawai ?? ($ver['nip_pegawai'] ?? '-'));

        $statusVer = ($ver && $ver['status'] === 'diverifikasi')
            ? 'TERVERIFIKASI'
            : strtoupper($ver['status'] ?? 'MENUNGGU VERIFIKASI');
        $waktuVer = htmlspecialchars($ver['tanggal_verifikasi'] ?? Carbon::now()->translatedFormat('d F Y, H:i'));
        $catatanVer = htmlspecialchars($ver['catatan'] ?? 'Penyerahan sampah fisik dan serah terima dana tunai telah diperiksa sesuai rekapitulasi sistem.');

        $totalKg = number_format((float) $ov['total_sampah_kg'], 2, ',', '.');
        $totalRp = number_format((float) $ov['total_nilai_rp'], 0, ',', '.');
        $tanggalCetak = Carbon::now()->translatedFormat('d F Y');

        $rows = '';
        foreach ($data['rincian_kategori'] as $idx => $kat) {
            $no = $idx + 1;
            $kode = htmlspecialchars((string) ($kat['kode'] ?? '-'));
            $nama = htmlspecialchars((string) $kat['nama_kategori']);
            $jenis = htmlspecialchars((string) ($kat['jenis'] ?? '-'));
            $berat = number_format((float) $kat['total_berat_kg'], 2, ',', '.');
            $nilai = number_format((float) $kat['total_nilai_rp'], 0, ',', '.');
            $rows .= "<tr>
                <td class='tc'>{$no}</td>
                <td class='tc'>{$kode}</td>
                <td>{$nama}</td>
                <td>{$jenis}</td>
                <td class='tr'>{$berat} Kg</td>
                <td class='tr'>Rp {$nilai}</td>
            </tr>";
        }
        if ($rows === '') {
            $rows = "<tr><td colspan='6' class='tc'>Tidak ada rincian setoran sampah pada periode ini.</td></tr>";
        }

        $html = <<<HTML
<!DOCTYPE html>
<html lang="id">
<head>
<meta charset="UTF-8">
<title>Berita Acara Serah Terima - {$periodeLabel}</title>
<style>
  @page { size: A4 portrait; margin: 18mm 18mm 18mm 18mm; }
  * { box-sizing: border-box; }
  body { font-family: 'Plus Jakarta Sans', 'Segoe UI', Arial, sans-serif; color: #111827; font-size: 11pt; line-height: 1.5; margin: 0; padding: 24px; background: #F9FAFB; }
  .sheet { max-width: 780px; margin: 0 auto; background: #FFFFFF; padding: 32px; border: 1px solid #E5E7EB; border-radius: 12px; }
  .toolbar { max-width: 780px; margin: 0 auto 14px auto; display: flex; justify-content: space-between; align-items: center; gap: 12px; }
  .btn-print { background: #005E3F; color: #FFFFFF; border: none; padding: 10px 18px; border-radius: 10px; font-weight: 600; font-size: 13px; cursor: pointer; }
  .btn-print:hover { background: #00422D; }
  .kop { border-bottom: 3px double #005E3F; padding-bottom: 12px; margin-bottom: 18px; display: flex; justify-content: space-between; align-items: flex-end; }
  .kop h1 { font-size: 15pt; margin: 0 0 2px 0; color: #005E3F; }
  .kop p { margin: 0; font-size: 9.5pt; color: #414B45; }
  .badge { display: inline-block; padding: 4px 10px; border-radius: 6px; font-size: 9pt; font-weight: 700; background: #E8F7F1; color: #005E3F; border: 1px solid #005E3F; }
  .title { text-align: center; margin: 16px 0; }
  .title h2 { font-size: 13pt; margin: 0; text-decoration: underline; letter-spacing: 0.4px; }
  .title p { margin: 4px 0 0 0; font-size: 10pt; color: #414B45; }
  .summary-grid { display: grid; grid-template-columns: repeat(3, 1fr); gap: 10px; margin: 14px 0 18px 0; }
  .sum-box { border: 1px solid #E5E7EB; border-radius: 8px; padding: 10px 12px; background: #F6FAF7; }
  .sum-lbl { font-size: 8.5pt; color: #414B45; }
  .sum-val { font-size: 12pt; font-weight: 700; color: #111827; margin-top: 2px; font-variant-numeric: tabular-nums; }
  table { width: 100%; border-collapse: collapse; margin: 12px 0 18px 0; font-size: 10pt; }
  th, td { border: 1px solid #D1D5DB; padding: 7px 9px; }
  th { background: #F6FAF7; color: #111827; font-weight: 700; text-align: left; }
  .tc { text-align: center; }
  .tr { text-align: right; font-variant-numeric: tabular-nums; }
  .total-row td { background: #E8F7F1; font-weight: 700; color: #005E3F; }
  .note-box { border: 1px solid #E5E7EB; background: #F9FAFB; border-radius: 8px; padding: 10px 12px; font-size: 9.5pt; margin-bottom: 24px; }
  .sign-grid { display: grid; grid-template-columns: 1fr 1fr; gap: 36px; margin-top: 24px; text-align: center; }
  .sign-space { height: 68px; }
  .sign-name { font-weight: 700; text-decoration: underline; }
  .sign-sub { font-size: 9pt; color: #414B45; }
  @media print {
    body { background: #FFFFFF; padding: 0; }
    .sheet { border: none; border-radius: 0; padding: 0; max-width: 100%; }
    .toolbar { display: none; }
  }
</style>
</head>
<body>
  <div class="toolbar">
    <span style="font-size:13px;color:#414B45;">Pratinjau Berita Acara — gunakan <strong>Save as PDF</strong> pada dialog cetak.</span>
    <button class="btn-print" onclick="window.print()">Cetak / Simpan PDF</button>
  </div>
  <div class="sheet">
    <div class="kop">
      <div>
        <h1>DINAS LINGKUNGAN HIDUP (DLH)</h1>
        <p>Sistem Pengawasan Bank Sampah Unit · Eco Plamo</p>
      </div>
      <span class="badge">{$statusVer}</span>
    </div>

    <div class="title">
      <h2>BERITA ACARA SERAH TERIMA SAMPAH &amp; DANA TUNAI</h2>
      <p>Periode Rekapitulasi: <strong>{$periodeLabel}</strong> · Tanggal Cetak: {$tanggalCetak}</p>
    </div>

    <p>Pada hari ini, tanggal <strong>{$tanggalCetak}</strong>, telah dilakukan pencocokan data timbangan fisik sampah dan serah terima dana tunai antara Pengurus Bank Sampah Unit (Pihak Pertama) dengan Petugas Dinas Lingkungan Hidup (Pihak Kedua) dengan rincian sebagai berikut:</p>

    <div class="summary-grid">
      <div class="sum-box">
        <div class="sum-lbl">Total Berat Sampah</div>
        <div class="sum-val">{$totalKg} Kg</div>
      </div>
      <div class="sum-box">
        <div class="sum-lbl">Total Nilai Konversi / Dana Tunai</div>
        <div class="sum-val">Rp {$totalRp}</div>
      </div>
      <div class="sum-box">
        <div class="sum-lbl">Nasabah Aktif Terdaftar</div>
        <div class="sum-val">{$ov['total_warga']} Warga</div>
      </div>
    </div>

    <table>
      <thead>
        <tr>
          <th class="tc" style="width:40px;">No</th>
          <th class="tc" style="width:65px;">Kode</th>
          <th>Kategori Sampah</th>
          <th>Jenis</th>
          <th class="tr">Berat (Kg)</th>
          <th class="tr">Nilai Konversi (Rp)</th>
        </tr>
      </thead>
      <tbody>
        {$rows}
        <tr class="total-row">
          <td colspan="4" class="tr">TOTAL KESELURUHAN</td>
          <td class="tr">{$totalKg} Kg</td>
          <td class="tr">Rp {$totalRp}</td>
        </tr>
      </tbody>
    </table>

    <div class="note-box">
      <strong>Status Verifikasi Sistem:</strong> {$statusVer} (Waktu: {$waktuVer})<br>
      <strong>Catatan Pemeriksaan:</strong> {$catatanVer}
    </div>

    <div class="sign-grid">
      <div>
        <p>Pihak Pertama,<br>{$jabatanPengurus}</p>
        <div class="sign-space"></div>
        <div class="sign-name">{$namaPengurus}</div>
        <div class="sign-sub">Bank Sampah Unit Eco Plamo</div>
      </div>
      <div>
        <p>Pihak Kedua,<br>Petugas Verifikator DLH</p>
        <div class="sign-space"></div>
        <div class="sign-name">{$namaDlh}</div>
        <div class="sign-sub">NIP. {$nipDlh}</div>
      </div>
    </div>
  </div>
</body>
</html>
HTML;

        return response($html, 200, [
            'Content-Type' => 'text/html; charset=UTF-8',
        ]);
    }

    /**
     * Helper terpadu menghitung agregat kawasan agar dashboard, Excel, dan Berita Acara konsisten.
     */
    private function buildAgregatData(int $bulan, int $tahun, bool $semuaPeriode): array
    {
        $totalRtRw = Pengurus::count();
        $totalWargaAktif = Warga::where('status_verifikasi', 'terverifikasi')->count();
        if ($totalWargaAktif === 0) {
            $totalWargaAktif = Warga::count();
        }
        $totalKategori = KategoriSampah::where('status', 'aktif')->count();
        $totalLaporan = VerifikasiLaporan::count();

        // Snapshot periode: bila laporan bulan ini sudah pernah dikirim,
        // angka & rincian hanya mencakup setoran/pencairan yang divalidasi
        // sebelum tanggal_kirim terakhir — agar headline tidak selisih
        // dengan rincian per jenis akibat setoran yang disetujui belakangan.
        // tanggal_kirim tidak berubah saat DLH memverifikasi (updated_at berubah).
        $verifikasiPeriode = null;
        $cutoffVerifikasi = null;
        if (!$semuaPeriode) {
            $verifikasiPeriode = VerifikasiLaporan::where('bulan', $bulan)->where('tahun', $tahun)->first();
            if ($verifikasiPeriode) {
                // Baris lama sebelum kolom tanggal_kirim: fallback created_at
                // (waktu kirim pertama) — lebih stabil daripada updated_at.
                $cutoffVerifikasi = $verifikasiPeriode->tanggal_kirim ?? $verifikasiPeriode->created_at;
            }
        }

        $setoranQuery = Setoran::where('status', 'disetujui');
        $pencairanQuery = Pencairan::where('status', 'disetujui');
        $detailQuery = DB::table('detail_setoran')
            ->join('setoran', 'detail_setoran.id_setoran', '=', 'setoran.id_setoran')
            ->join('kategori_sampah', 'detail_setoran.id_kategori', '=', 'kategori_sampah.id_kategori')
            ->where('setoran.status', 'disetujui');

        if (!$semuaPeriode) {
            $setoranQuery->whereMonth('tanggal', $bulan)->whereYear('tanggal', $tahun);
            $pencairanQuery->whereMonth('tanggal_validasi', $bulan)->whereYear('tanggal_validasi', $tahun);
            $detailQuery->whereMonth('setoran.tanggal', $bulan)->whereYear('setoran.tanggal', $tahun);
            if ($cutoffVerifikasi) {
                $setoranQuery->where('tanggal_validasi', '<=', $cutoffVerifikasi);
                $pencairanQuery->where('tanggal_validasi', '<=', $cutoffVerifikasi);
                $detailQuery->where('setoran.tanggal_validasi', '<=', $cutoffVerifikasi);
            }
        }

        $rincianKategori = $detailQuery
            ->select(
                DB::raw("COALESCE(NULLIF(TRIM(kategori_sampah.jenis), ''), 'Lainnya') as kategori_utama"),
                DB::raw('COUNT(DISTINCT detail_setoran.id_setoran) as jumlah_transaksi'),
                DB::raw('COUNT(DISTINCT kategori_sampah.id_kategori) as jumlah_item'),
                DB::raw('SUM(detail_setoran.berat_kg) as total_berat_kg'),
                DB::raw('SUM(detail_setoran.subtotal_rp) as total_nilai_rp')
            )
            ->groupBy('kategori_utama')
            ->orderByDesc('total_berat_kg')
            ->get()
            ->map(fn ($row) => [
                'kode' => strtoupper(substr((string) $row->kategori_utama, 0, 3)),
                'nama_kategori' => $row->kategori_utama,
                'jenis' => $row->kategori_utama,
                'jumlah_item' => (int) $row->jumlah_item,
                'satuan' => 'Kg',
                'jumlah_transaksi' => (int) $row->jumlah_transaksi,
                'total_berat_kg' => round((float) $row->total_berat_kg, 2),
                'total_nilai_rp' => round((float) $row->total_nilai_rp, 2),
            ])
            ->values()
            ->all();

        $totalSampahKg = round((float) $setoranQuery->sum('total_berat_kg'), 2);
        $totalNilaiRp = round((float) $setoranQuery->sum('total_nilai_rp'), 2);
        $totalDicairkanRp = round((float) $pencairanQuery->sum('nominal_pencairan'), 2);
        $estimasiCo2Reduction = round($totalSampahKg * 1.5, 1);

        $minyakKg = (float) collect($rincianKategori)
            ->filter(fn ($k) => stripos((string) $k['nama_kategori'], 'minyak') !== false || stripos((string) $k['nama_kategori'], 'jelantah') !== false)
            ->sum('total_berat_kg');

        $verifikasiMenunggu = VerifikasiLaporan::where('status', 'menunggu')->count();

        // Periode yang sudah diverifikasi: angka headline mengikuti total
        // tersimpan pada verifikasi (bisa berupa total laporan manual pengurus),
        // bukan hitung ulang — menjaga dashboard, Excel, dan Berita Acara konsisten.
        if (!$semuaPeriode && $verifikasiPeriode && $verifikasiPeriode->status === 'diverifikasi') {
            if ((float) $verifikasiPeriode->total_volume_kg > 0) {
                $totalSampahKg = round((float) $verifikasiPeriode->total_volume_kg, 2);
            }
            if ((float) $verifikasiPeriode->total_insentif_rp > 0) {
                $totalNilaiRp = round((float) $verifikasiPeriode->total_insentif_rp, 2);
            }
            $estimasiCo2Reduction = round($totalSampahKg * 1.5, 1);
        }

        // Pengawasan setoran & pengurus pencatat untuk DLH Web
        $riwayatSetoranQuery = Setoran::with(['warga.user', 'pengurus.user'])
            ->where('status', 'disetujui')
            ->orderByDesc('tanggal')
            ->orderByDesc('id_setoran');
        if (!$semuaPeriode) {
            $riwayatSetoranQuery->whereMonth('tanggal', $bulan)->whereYear('tanggal', $tahun);
        }
        $riwayatSetoran = $riwayatSetoranQuery
            ->limit(25)
            ->get()
            ->map(fn ($s) => [
                'id_setoran' => $s->id_setoran,
                'tanggal' => Carbon::parse($s->tanggal)->translatedFormat('d M Y'),
                'nama_warga' => $s->warga?->user?->nama_lengkap ?? '-',
                'nama_pengurus' => $s->pengurus?->user?->nama_lengkap ?? '-',
                'total_berat_kg' => round((float) $s->total_berat_kg, 2),
                'total_nilai_rp' => round((float) $s->total_nilai_rp, 2),
            ])
            ->values()
            ->all();

        $daftarPengurus = Pengurus::with('user')
            ->get()
            ->map(fn ($p) => [
                'id_pengguna' => $p->id_pengguna,
                'nama_lengkap' => $p->user?->nama_lengkap ?? '-',
                'no_whatsapp' => $p->user?->no_whatsapp ?? '-',
                'jabatan' => $p->jabatan ?? 'Pengurus Posko',
            ])
            ->values()
            ->all();

        $periodeLabel = $semuaPeriode
            ? 'Semua Periode'
            : Carbon::createFromDate($tahun, $bulan, 1)->translatedFormat('F Y');

        return [
            'periode' => [
                'bulan' => $bulan,
                'tahun' => $tahun,
                'semua_periode' => $semuaPeriode,
                'label' => $periodeLabel,
            ],
            'overview' => [
                'total_rt_rw' => $totalRtRw,
                'total_warga' => $totalWargaAktif,
                'total_sampah_kg' => $totalSampahKg,
                'total_nilai_rp' => $totalNilaiRp,
                'total_dicairkan_rp' => $totalDicairkanRp,
                'co2_reduced_kg' => $estimasiCo2Reduction,
            ],
            'rincian_kategori' => $rincianKategori,
            'riwayat_setoran' => $riwayatSetoran,
            'daftar_pengurus' => $daftarPengurus,
            'verifikasi_periode' => $verifikasiPeriode ? [
                'id_verifikasi' => $verifikasiPeriode->id_verifikasi,
                'status' => $verifikasiPeriode->status,
                'nip_pegawai' => $verifikasiPeriode->nip_pegawai,
                'catatan' => $verifikasiPeriode->catatan,
                'tanggal_verifikasi' => $verifikasiPeriode->tanggal_verifikasi
                    ? Carbon::parse($verifikasiPeriode->tanggal_verifikasi)->translatedFormat('d M Y, H:i')
                    : null,
            ] : [
                'id_verifikasi' => null,
                'status' => 'menunggu',
                'nip_pegawai' => null,
                'catatan' => null,
                'tanggal_verifikasi' => null,
            ],
            'monitoring' => [
                [
                    'title' => 'Reduksi Emisi',
                    'status' => number_format($estimasiCo2Reduction, 1, ',', '.') . ' kg CO2eq',
                    'description' => 'Estimasi dari ' . number_format($totalSampahKg, 1, ',', '.') . ' kg sampah terkelola',
                    'color' => 'primary',
                ],
                [
                    'title' => 'Pengolahan Minyak Jelantah',
                    'status' => number_format($minyakKg, 1, ',', '.') . ' Kg',
                    'description' => $minyakKg > 0 ? 'Terkumpul melalui bank sampah warga' : 'Belum ada setoran jelantah pada periode ini',
                    'color' => 'accentDark',
                ],
                [
                    'title' => 'Tingkat Daur Ulang',
                    'status' => number_format($totalSampahKg, 1, ',', '.') . ' Kg Terkelola',
                    'description' => $totalKategori . ' kategori aktif · ' . $verifikasiMenunggu . ' laporan menunggu verifikasi',
                    'color' => 'warningDark',
                ],
            ],
            'data_terkini' => [
                'laporan' => $totalLaporan,
                'warga' => $totalWargaAktif,
                'kategori' => $totalKategori,
            ],
        ];
    }
}
