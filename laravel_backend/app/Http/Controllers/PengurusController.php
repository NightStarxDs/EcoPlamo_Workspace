<?php

namespace App\Http\Controllers;

use App\Models\Warga;
use App\Models\Setoran;
use App\Models\DetailSetoran;
use App\Models\Pencairan;
use App\Models\KategoriSampah;
use App\Models\Pengumuman;
use App\Models\MutasiSaldo;
use App\Models\PengaturanPencairan;
use App\Models\VerifikasiLaporan;
use App\Services\NotifikasiService;
use App\Services\SimpleXlsxExport;
use Carbon\Carbon;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\URL;
use Illuminate\Support\Facades\Validator;

class PengurusController extends Controller
{
    /**
     * Mengambil data real-time dashboard pengurus RT/RW dari database.
     * GET /api/pengurus/dashboard
     */
    public function dashboard(Request $request)
    {
        $user = $request->user();
        $pengurus = $user ? $user->pengurus : null;

        // 1. Overview Badges (hanya hitung setoran yang sudah disetujui)
        $totalWarga = Warga::count();
        $totalSampahKg = (float) Setoran::where('status', 'disetujui')->sum('total_berat_kg');
        $totalSetoran = Setoran::where('status', 'disetujui')->count();
        $setoranMenunggu = Setoran::where('status', 'menunggu')->count();
        $pencairanMenunggu = Pencairan::where('status', 'menunggu')->count();

        // 2. Aktivitas Terkini (Gabungan Setoran Terbaru dan Pendaftaran Warga Baru)
        $recentSetorans = Setoran::with(['warga.user'])
            ->where('status', 'disetujui')
            ->orderByDesc('tanggal')
            ->orderByDesc('id_setoran')
            ->limit(4)
            ->get();

        $aktivitas = [];
        foreach ($recentSetorans as $s) {
            $wargaNama = $s->warga && $s->warga->user ? $s->warga->user->nama_lengkap : 'Warga';
            $aktivitas[] = [
                'type' => 'setoran',
                'title' => 'Setoran Sampah',
                'description' => $wargaNama . ' (' . number_format($s->total_berat_kg, 1, ',', '.') . ' Kg)',
                'value' => '+Rp ' . number_format($s->total_nilai_rp, 0, ',', '.'),
                'time' => $s->tanggal ? Carbon::parse($s->tanggal)->diffForHumans() : 'Baru saja',
                'icon' => 'delete_outline_rounded',
            ];
        }

        // Tambahkan warga baru terdaftar jika aktivitas setoran masih sedikit
        $recentWarga = Warga::with('user')->orderByDesc('id_pengguna')->limit(2)->get();
        foreach ($recentWarga as $rw) {
            if ($rw->user) {
                $aktivitas[] = [
                    'type' => 'warga_baru',
                    'title' => 'Warga Terdaftar',
                    'description' => $rw->user->nama_lengkap . ' (' . ($rw->alamat ?? 'Warga') . ')',
                    'value' => ucfirst($rw->status_verifikasi ?? 'menunggu'),
                    'time' => $rw->created_at ? Carbon::parse($rw->created_at)->diffForHumans() : 'Baru saja',
                    'icon' => 'person_add',
                ];
            }
        }

        // 3. Statistik Breakdown Per Kategori Sampah (setoran disetujui)
        // Gunakan field 'jenis' untuk konsistensi dengan pill di katalog
        $kategoriStats = DetailSetoran::join('setoran', 'detail_setoran.id_setoran', '=', 'setoran.id_setoran')
            ->join('kategori_sampah', 'detail_setoran.id_kategori', '=', 'kategori_sampah.id_kategori')
            ->where('setoran.status', 'disetujui')
            ->select(
                DB::raw("COALESCE(NULLIF(TRIM(kategori_sampah.jenis), ''), 'Lainnya') as kategori_utama"),
                DB::raw('SUM(detail_setoran.berat_kg) as total_berat'),
                DB::raw('SUM(detail_setoran.subtotal_rp) as total_rp')
            )
            ->groupBy('kategori_utama')
            ->get()
            ->map(function ($item) use ($totalSampahKg) {
                $nama = $item->kategori_utama;
                $berat = (float) $item->total_berat;
                $persen = $totalSampahKg > 0 ? round(($berat / $totalSampahKg) * 100, 1) : 0;
                return [
                    'kategori' => $nama,
                    'total_kg' => $berat,
                    'total_rp' => (float) $item->total_rp,
                    'persentase' => $persen,
                ];
            })
            ->sortByDesc('total_kg')
            ->values();

        return response()->json([
            'success' => true,
            'data' => [
                'user' => [
                    'nama_lengkap' => $user ? $user->nama_lengkap : 'Pengurus RT/RW',
                    'jabatan' => $pengurus ? $pengurus->jabatan : 'Pengurus RT/RW',
                ],
                'overview' => [
                    'total_warga' => $totalWarga,
                    'total_sampah_kg' => $totalSampahKg,
                    'total_setoran' => $totalSetoran,
                    'setoran_menunggu' => $setoranMenunggu,
                    'pencairan_menunggu' => $pencairanMenunggu,
                ],
                'aktivitas' => $aktivitas,
                'statistik_kategori' => $kategoriStats,
            ],
        ]);
    }

    /**
     * Mengambil daftar warga untuk verifikasi pendaftaran & pembayaran kas posko.
     * GET /api/pengurus/verifikasi-warga
     */
    public function getDaftarVerifikasi(Request $request)
    {
        $status = $request->query('status', 'menunggu');
        $search = $request->query('search', '');

        $query = Warga::with(['user:id_pengguna,nama_lengkap,no_whatsapp,created_at']);

        if ($status !== 'semua' && in_array($status, ['menunggu', 'terverifikasi', 'ditolak'])) {
            $query->where('status_verifikasi', $status);
        }

        if (!empty($search)) {
            $query->where(function ($q) use ($search) {
                $q->where('nomor_tiket', 'LIKE', "%{$search}%")
                  ->orWhere('alamat', 'LIKE', "%{$search}%")
                  ->orWhereHas('user', function ($qu) use ($search) {
                      $qu->where('nama_lengkap', 'LIKE', "%{$search}%")
                         ->orWhere('no_whatsapp', 'LIKE', "%{$search}%");
                  });
            });
        }

        $query->orderByDesc('id_pengguna');

        $mapWarga = function ($w) {
            return [
                'id_pengguna'        => $w->id_pengguna,
                'nomor_tiket'        => $w->nomor_tiket ?? ('REG-' . str_pad($w->id_pengguna, 4, '0', STR_PAD_LEFT)),
                'nama_lengkap'       => $w->user->nama_lengkap ?? 'Warga Plamo',
                'no_whatsapp'        => $w->user->no_whatsapp ?? '-',
                'alamat'             => $w->alamat ?? '-',
                'tipe_hunian'        => $w->tipe_hunian ?? 'rumah_biasa',
                'status_verifikasi'  => $w->status_verifikasi ?? 'menunggu',
                'status_pembayaran'  => $w->status_pembayaran ?? 'belum_lunas',
                'uang_pendaftaran'   => (float) ($w->uang_pendaftaran ?? 10000),
                'catatan_verifikasi' => $w->catatan_verifikasi,
                'verified_at'        => $w->verified_at,
                'created_at'         => $w->user->created_at ? $w->user->created_at->format('d M Y, H:i') : null,
            ];
        };

        $counts = [
            'menunggu'      => Warga::where('status_verifikasi', 'menunggu')->count(),
            'terverifikasi' => Warga::where('status_verifikasi', 'terverifikasi')->count(),
            'ditolak'       => Warga::where('status_verifikasi', 'ditolak')->count(),
        ];

        $meta = null;
        if ($request->query->has('page')) {
            $perPage = min(50, max(1, (int) $request->query('per_page', 20)));
            $page = max(1, (int) $request->query('page'));
            $paginator = $query->paginate($perPage, ['*'], 'page', $page);
            $list = collect($paginator->items())->map($mapWarga)->values();
            $meta = [
                'page' => $paginator->currentPage(),
                'per_page' => $paginator->perPage(),
                'total' => $paginator->total(),
                'has_more' => $paginator->hasMorePages(),
            ];
        } else {
            $list = $query->limit(200)->get()->map($mapWarga)->values();
        }

        return response()->json([
            'success' => true,
            'counts'  => $counts,
            'data'    => $list,
            'meta'    => $meta,
        ]);
    }

    /**
     * Menyetujui pendaftaran warga dan mengkonfirmasi penerimaan uang kas posko.
     * POST /api/pengurus/verifikasi-warga/{id}/setujui
     */
    public function setujuiWarga(Request $request, $id_pengguna)
    {
        $validator = Validator::make($request->all(), [
            'uang_pendaftaran' => 'nullable|numeric|min:0',
            'catatan' => 'nullable|string|max:500',
        ]);

        if ($validator->fails()) {
            return response()->json([
                'success' => false,
                'message' => $validator->errors()->first(),
            ], 422);
        }

        $warga = Warga::with('user')->find($id_pengguna);

        if (!$warga) {
            return response()->json([
                'success' => false,
                'message' => 'Data warga tidak ditemukan.',
            ], 404);
        }

        if (($warga->status_verifikasi ?? 'menunggu') === 'terverifikasi') {
            return response()->json([
                'success' => false,
                'message' => 'Warga ini sudah terverifikasi sebelumnya.',
            ], 422);
        }

        $petugas = $request->user();

        $warga->status_verifikasi = 'terverifikasi';
        $warga->status_pembayaran = 'lunas';
        $warga->uang_pendaftaran = $request->input('uang_pendaftaran', 10000.00);
        $warga->verified_at = now();
        $warga->verified_by = $petugas ? $petugas->id_pengguna : null;
        $warga->catatan_verifikasi = $request->input('catatan', 'Telah diverifikasi dan uang kas pendaftaran telah lunas.');
        $warga->save();

        app(NotifikasiService::class)->kirimPersonal(
            $warga->id_pengguna,
            'verifikasi',
            'Akun Warga Diverifikasi',
            'Selamat! Akun Eco Plamo Anda telah aktif dan siap digunakan untuk setor sampah.',
            kirimWhatsapp: true,
            pengirim: $petugas->nama_lengkap ?? 'Pengurus Posko'
        );

        return response()->json([
            'success' => true,
            'message' => "Warga {$warga->user->nama_lengkap} berhasil diverifikasi! Akun warga kini aktif.",
            'data'    => [
                'id_pengguna'       => $warga->id_pengguna,
                'status_verifikasi' => $warga->status_verifikasi,
                'status_pembayaran' => $warga->status_pembayaran,
                'uang_pendaftaran'  => (float) $warga->uang_pendaftaran,
                'verified_at'       => $warga->verified_at,
            ],
        ]);
    }

    /**
     * Menolak permohonan pendaftaran warga (misal: bukan warga setempat).
     * POST /api/pengurus/verifikasi-warga/{id}/tolak
     */
    public function tolakWarga(Request $request, $id_pengguna)
    {
        $validator = Validator::make($request->all(), [
            'alasan' => 'required|string|max:255',
        ], [
            'alasan.required' => 'Alasan penolakan wajib diisi agar warga mendapat kejelasan.',
        ]);

        if ($validator->fails()) {
            return response()->json([
                'success' => false,
                'message' => $validator->errors()->first(),
            ], 422);
        }

        $warga = Warga::with('user')->find($id_pengguna);

        if (!$warga) {
            return response()->json([
                'success' => false,
                'message' => 'Data warga tidak ditemukan.',
            ], 404);
        }

        if (($warga->status_verifikasi ?? 'menunggu') === 'terverifikasi') {
            return response()->json([
                'success' => false,
                'message' => 'Warga ini sudah terverifikasi sebelumnya dan tidak dapat ditolak.',
            ], 422);
        }

        $petugas = $request->user();

        $warga->status_verifikasi = 'ditolak';
        $warga->catatan_verifikasi = $request->alasan;
        $warga->verified_at = now();
        $warga->verified_by = $petugas ? $petugas->id_pengguna : null;
        $warga->save();

        // Cabut seluruh token aktif agar sesi lama langsung tidak berlaku.
        if ($warga->user) {
            $warga->user->tokens()->delete();
        }

        app(NotifikasiService::class)->kirimPersonal(
            $warga->id_pengguna,
            'verifikasi',
            'Pendaftaran Ditolak',
            'Maaf, verifikasi akun Anda ditolak: ' . $request->alasan,
            kirimWhatsapp: true,
            pengirim: $petugas->nama_lengkap ?? 'Pengurus Posko'
        );

        return response()->json([
            'success' => true,
            'message' => "Pendaftaran warga {$warga->user->nama_lengkap} telah ditolak.",
            'data'    => [
                'id_pengguna'        => $warga->id_pengguna,
                'status_verifikasi'  => $warga->status_verifikasi,
                'catatan_verifikasi' => $warga->catatan_verifikasi,
            ],
        ]);
    }

    /**
     * Mengambil daftar seluruh warga beserta ringkasan saldo & setoran.
     * GET /api/pengurus/warga-list
     */
    public function wargaList()
    {
        $wargas = Warga::with('user')
            ->withSum('setoran', 'total_berat_kg')
            ->withCount('setoran')
            ->limit(500)
            ->get()
            ->map(function ($w) {
            return [
                'id_warga' => $w->id_pengguna,
                'nama_lengkap' => $w->user ? $w->user->nama_lengkap : 'Warga',
                'no_whatsapp' => $w->user ? $w->user->no_whatsapp : '-',
                'alamat' => $w->alamat ?? '-',
                'total_saldo' => (float) $w->total_saldo,
                'total_setoran' => (int) $w->setoran_count,
                'total_berat_kg' => (float) $w->setoran_sum_total_berat_kg,
                'status_verifikasi' => $w->status_verifikasi ?? 'terverifikasi',
            ];
        });

        return response()->json([
            'success' => true,
            'data' => $wargas,
        ]);
    }

    /**
     * Daftar pengajuan setoran warga untuk divalidasi pengurus (US-04).
     * GET /api/pengurus/setoran?status=menunggu|disetujui|ditolak|semua&q=
     */
    public function setoranList(Request $request)
    {
        $status = $request->get('status', 'menunggu');
        $q = trim((string) $request->get('q', ''));
        $hunian = trim((string) $request->get('hunian', ''));

        $query = Setoran::with(['warga.user', 'details.kategori'])
            ->orderByRaw("CASE WHEN status = 'menunggu' THEN 0 ELSE 1 END")
            ->orderByDesc('id_setoran');

        if (in_array($status, ['menunggu', 'disetujui', 'ditolak'], true)) {
            $query->where('status', $status);
        }

        if ($q !== '') {
            $query->whereHas('warga', function ($wq) use ($q) {
                $wq->where('alamat', 'like', "%{$q}%")
                    ->orWhere('nomor_hunian', 'like', "%{$q}%")
                    ->orWhere('nomor_tiket', 'like', "%{$q}%")
                    ->orWhereHas('user', fn ($uq) => $uq->where('nama_lengkap', 'like', "%{$q}%")
                        ->orWhere('no_whatsapp', 'like', "%{$q}%"));
            });
        }

        if ($hunian !== '') {
            $tipeValues = [];
            foreach (explode(',', $hunian) as $h) {
                $tipeValues = array_merge($tipeValues, match (trim($h)) {
                    'rumah'     => ['rumah', 'rumah_biasa'],
                    'kos'       => ['kos', 'rumah_kos', 'kos_kontrakan'],
                    'ruko'      => ['ruko'],
                    'kontrakan' => ['kontrakan'],
                    default     => [trim($h)],
                });
            }
            $query->whereHas('warga', fn ($wq) => $wq->whereIn('tipe_hunian', array_values(array_unique($tipeValues))));
        }

        $mapSetoran = function ($s) {
            $warga = $s->warga;
            $user = $warga?->user;
            return [
                'id_setoran' => $s->id_setoran,
                'id_warga' => $s->id_warga,
                'nama_warga' => $user?->nama_lengkap ?? 'Warga',
                'no_whatsapp' => $user?->no_whatsapp ?? '-',
                'tipe_hunian' => $warga?->tipe_hunian ?? 'Rumah Biasa',
                'alamat' => $warga?->alamat ?? '-',
                'nomor_hunian' => $warga?->nomor_hunian,
                'nomor_tiket' => $warga?->nomor_tiket,
                'tanggal' => Carbon::parse($s->tanggal)->translatedFormat('d M Y'),
                'total_berat_kg' => (float) $s->total_berat_kg,
                'total_nilai_rp' => (float) $s->total_nilai_rp,
                'status' => $s->status ?? 'disetujui',
                'catatan' => $s->catatan,
                'tanggal_validasi' => $s->tanggal_validasi
                    ? Carbon::parse($s->tanggal_validasi)->translatedFormat('d M Y, H:i')
                    : null,
                'items' => $s->details->map(fn ($d) => [
                    'id_kategori' => $d->id_kategori,
                    'nama_kategori' => $d->kategori?->nama_kategori ?? 'Sampah',
                    'berat_kg' => (float) $d->berat_kg,
                    'harga_saat_setor' => (float) $d->harga_saat_setor,
                    'subtotal_rp' => (float) $d->subtotal_rp,
                ])->values(),
            ];
        };

        $meta = null;
        $ringkasan = null;
        if ($request->query->has('page')) {
            $statQuery = (clone $query)->toBase();
            $ringkasan = [
                'total' => (clone $query)->count(),
                'total_berat_kg' => (float) $statQuery->sum('total_berat_kg'),
                'total_nilai_rp' => (float) $statQuery->sum('total_nilai_rp'),
            ];
            $perPage = min(50, max(1, (int) $request->query('per_page', 20)));
            $page = max(1, (int) $request->query('page'));
            $paginator = $query->paginate($perPage, ['*'], 'page', $page);
            $list = collect($paginator->items())->map($mapSetoran)->values();
            $meta = [
                'page' => $paginator->currentPage(),
                'per_page' => $paginator->perPage(),
                'total' => $paginator->total(),
                'has_more' => $paginator->hasMorePages(),
            ];
        } else {
            $list = $query->limit(200)->get()->map($mapSetoran)->values();
        }

        return response()->json([
            'success' => true,
            'data' => $list,
            'meta' => $meta,
            'ringkasan' => $ringkasan,
        ]);
    }

    /**
     * Pengurus menyetujui atau menolak pengajuan setoran warga (US-04).
     * POST /api/pengurus/setoran/{id}/validasi
     */
    public function validasiSetoran(Request $request, int $id)
    {
        $user = $request->user();
        $request->validate([
            'aksi' => 'required|in:setujui,tolak',
            'catatan' => 'nullable|string|max:500',
            'items' => 'nullable|array|min:1',
            'items.*.id_kategori' => 'required_with:items|exists:kategori_sampah,id_kategori,status,aktif',
            'items.*.berat_kg' => 'required_with:items|numeric|min:0.1',
        ]);

        return DB::transaction(function () use ($request, $user, $id) {
            $setoran = Setoran::lockForUpdate()->findOrFail($id);
            if (($setoran->status ?? 'disetujui') !== 'menunggu') {
                return response()->json([
                    'success' => false,
                    'message' => 'Pengajuan setoran ini sudah divalidasi sebelumnya.',
                ], 422);
            }

            $setujui = $request->aksi === 'setujui';

            // Pengurus dapat menimbang ulang: items opsional berisi koreksi
            // berat per kategori. Total & rincian dihitung ulang sebelum saldo
            // dikreditkan agar nilai yang masuk selalu hasil timbangan posko.
            if ($setujui && $request->filled('items')) {
                // Koreksi hanya mengubah berat — harga tetap harga_saat_setor
                // yang tersimpan saat pengajuan; kategori baru memakai harga kini.
                $hargaTersimpan = $setoran->details()
                    ->pluck('harga_saat_setor', 'id_kategori');
                $totalBerat = 0.0;
                $totalNilai = 0.0;
                $detailData = [];
                foreach ($request->items as $item) {
                    $kategori = KategoriSampah::findOrFail($item['id_kategori']);
                    $berat = round((float) $item['berat_kg'], 2);
                    $harga = $hargaTersimpan->has($kategori->id_kategori)
                        ? (float) $hargaTersimpan[$kategori->id_kategori]
                        : (float) $kategori->harga_per_kg;
                    $subtotal = round($berat * $harga, 2);
                    $totalBerat += $berat;
                    $totalNilai += $subtotal;
                    $detailData[] = [
                        'id_kategori' => $kategori->id_kategori,
                        'berat_kg' => $berat,
                        'harga_saat_setor' => $harga,
                        'subtotal_rp' => $subtotal,
                    ];
                }
                $setoran->total_berat_kg = round($totalBerat, 2);
                $setoran->total_nilai_rp = round($totalNilai, 2);
                $setoran->details()->delete();
                foreach ($detailData as $d) {
                    $d['id_setoran'] = $setoran->id_setoran;
                    DetailSetoran::create($d);
                }
            }

            $setoran->status = $setujui ? 'disetujui' : 'ditolak';
            $setoran->id_pengurus = $user->id_pengguna;
            $setoran->tanggal_validasi = Carbon::now();
            if ($request->filled('catatan')) {
                $setoran->catatan = trim((string) $request->catatan);
            }
            $setoran->save();

            if ($setujui) {
                $warga = Warga::lockForUpdate()->findOrFail($setoran->id_warga);
                $warga->total_saldo = (float) $warga->total_saldo + (float) $setoran->total_nilai_rp;
                $warga->save();

                MutasiSaldo::create([
                    'id_warga' => $warga->id_pengguna,
                    'id_setoran' => $setoran->id_setoran,
                    'id_pencairan' => null,
                    'tipe' => 'kredit',
                    'nominal' => (float) $setoran->total_nilai_rp,
                    'saldo_setelah_mutasi' => (float) $warga->total_saldo,
                ]);
            }

            $nominalFmt = 'Rp ' . number_format((float) $setoran->total_nilai_rp, 0, ',', '.');
            DB::afterCommit(fn () => app(NotifikasiService::class)->kirimPersonal(
                (int) $setoran->id_warga,
                'setoran',
                $setujui ? 'Setoran Disetujui' : 'Setoran Ditolak',
                $setujui
                    ? "Setoran {$setoran->total_berat_kg} Kg disetujui. Saldo bertambah {$nominalFmt}."
                    : ('Pengajuan setoran ditolak.' . ($setoran->catatan ? " Catatan: {$setoran->catatan}" : '')),
                kirimWhatsapp: true,
                pengirim: $user->nama_lengkap ?? 'Pengurus Posko'
            ));

            return response()->json([
                'success' => true,
                'message' => $setujui
                    ? 'Setoran disetujui dan saldo warga otomatis bertambah.'
                    : 'Pengajuan setoran warga ditolak.',
                'data' => [
                    'id_setoran' => $setoran->id_setoran,
                    'status' => $setoran->status,
                ],
            ]);
        });
    }

    /**
     * Mencatat transaksi setoran sampah warga (fallback langsung pengurus).
     * POST /api/pengurus/setoran
     */
    public function catatSetoran(Request $request)
    {
        $user = $request->user();

        $request->validate([
            'id_warga' => 'required|exists:warga,id_pengguna',
            'items' => 'required|array|min:1',
            'items.*.id_kategori' => 'required|exists:kategori_sampah,id_kategori,status,aktif',
            'items.*.berat_kg' => 'required|numeric|min:0.1',
        ]);

        return DB::transaction(function () use ($request, $user) {
            $warga = Warga::lockForUpdate()->findOrFail($request->id_warga);
            if (($warga->status_verifikasi ?? 'menunggu') !== 'terverifikasi') {
                return response()->json([
                    'success' => false,
                    'message' => 'Hanya warga yang sudah terverifikasi yang dapat dicatat setorannya.',
                ], 422);
            }

            $totalBerat = 0.0;
            $totalNilai = 0.0;
            $detailData = [];

            foreach ($request->items as $item) {
                $kategori = KategoriSampah::findOrFail($item['id_kategori']);
                $berat = round((float) $item['berat_kg'], 2);
                $subtotal = round($berat * (float) $kategori->harga_per_kg, 2);

                $totalBerat += $berat;
                $totalNilai += $subtotal;

                $detailData[] = [
                    'id_kategori' => $kategori->id_kategori,
                    'berat_kg' => $berat,
                    'harga_saat_setor' => (float) $kategori->harga_per_kg,
                    'subtotal_rp' => $subtotal,
                ];
            }

            $setoran = Setoran::create([
                'id_warga' => $request->id_warga,
                'id_pengurus' => $user->id_pengguna,
                'tanggal' => Carbon::now(),
                'total_berat_kg' => $totalBerat,
                'total_nilai_rp' => $totalNilai,
                'status' => 'disetujui',
                'tanggal_validasi' => Carbon::now(),
            ]);

            foreach ($detailData as $d) {
                $d['id_setoran'] = $setoran->id_setoran;
                DetailSetoran::create($d);
            }

            // Tambah saldo warga (baris sudah di-lock di awal transaksi)
            $saldoSesudahnya = (float) $warga->total_saldo + $totalNilai;
            $warga->total_saldo = $saldoSesudahnya;
            $warga->save();

            // Catat ke mutasi saldo (kredit) — skema hanya punya
            // saldo_setelah_mutasi; keterangan dirender dari relasi.
            MutasiSaldo::create([
                'id_warga' => $warga->id_pengguna,
                'id_setoran' => $setoran->id_setoran,
                'id_pencairan' => null,
                'tipe' => 'kredit',
                'nominal' => $totalNilai,
                'saldo_setelah_mutasi' => $saldoSesudahnya,
            ]);

            $nominalFmt = 'Rp ' . number_format($totalNilai, 0, ',', '.');
            DB::afterCommit(fn () => app(NotifikasiService::class)->kirimPersonal(
                (int) $warga->id_pengguna,
                'setoran',
                'Setoran Dicatat',
                "Setoran {$totalBerat} Kg dicatat langsung oleh pengurus dan disetujui. Saldo bertambah {$nominalFmt}.",
                kirimWhatsapp: true,
                pengirim: $user->nama_lengkap ?? 'Pengurus Posko'
            ));

            return response()->json([
                'success' => true,
                'message' => 'Setoran sampah berhasil dicatat!',
                'data' => [
                    'id_setoran' => $setoran->id_setoran,
                    'total_berat_kg' => $totalBerat,
                    'total_nilai_rp' => $totalNilai,
                    'total_saldo_sekarang' => $saldoSesudahnya,
                ],
            ], 201);
        });
    }

    /**
     * Mengambil daftar pencairan dana warga untuk validasi pengurus.
     * GET /api/pengurus/pencairan
     */
    public function pencairanList(Request $request)
    {
        $status = $request->get('status');

        $query = Pencairan::with(['warga.user', 'pengurusValidasi.user']);
        if ($status && in_array($status, ['menunggu', 'disetujui', 'ditolak'])) {
            $query->where('status', $status);
        }

        $query->orderByDesc('tanggal_pengajuan');

        $counts = [
            'menunggu'   => Pencairan::where('status', 'menunggu')->count(),
            'disetujui'  => Pencairan::where('status', 'disetujui')->count(),
            'ditolak'    => Pencairan::where('status', 'ditolak')->count(),
        ];

        $mapPencairan = function ($p) {
            return [
                'id_pencairan' => $p->id_pencairan,
                'id_warga' => $p->id_warga,
                'nama_warga' => $p->warga && $p->warga->user ? $p->warga->user->nama_lengkap : 'Warga',
                'no_whatsapp' => $p->warga && $p->warga->user ? $p->warga->user->no_whatsapp : '-',
                'alamat' => $p->warga ? $p->warga->alamat : '-',
                'tipe_hunian' => $p->warga ? $p->warga->tipe_hunian : '-',
                'nomor_pintu' => $p->warga ? ($p->warga->nomor_hunian ?? $p->warga->nomor_unit ?? '-') : '-',
                'nominal_pencairan' => (float) $p->nominal_pencairan,
                'status' => $p->status,
                'tanggal_pengajuan' => $p->tanggal_pengajuan ? Carbon::parse($p->tanggal_pengajuan)->format('d M Y, H:i') : '-',
                'tanggal_validasi' => $p->tanggal_validasi ? Carbon::parse($p->tanggal_validasi)->format('d M Y, H:i') : null,
                'validasi_oleh' => $p->pengurusValidasi && $p->pengurusValidasi->user ? $p->pengurusValidasi->user->nama_lengkap : null,
            ];
        };

        $meta = null;
        if ($request->query->has('page')) {
            $perPage = min(50, max(1, (int) $request->query('per_page', 20)));
            $page = max(1, (int) $request->query('page'));
            $paginator = $query->paginate($perPage, ['*'], 'page', $page);
            $pencairan = collect($paginator->items())->map($mapPencairan)->values();
            $meta = [
                'page' => $paginator->currentPage(),
                'per_page' => $paginator->perPage(),
                'total' => $paginator->total(),
                'has_more' => $paginator->hasMorePages(),
            ];
        } else {
            $pencairan = $query->limit(200)->get()->map($mapPencairan)->values();
        }

        return response()->json([
            'success' => true,
            'counts' => $counts,
            'data' => $pencairan,
            'meta' => $meta,
        ]);
    }

    /**
     * Memvalidasi pengajuan pencairan (setujui / tolak).
     * POST /api/pengurus/pencairan/{id}/validasi
     */
    public function validasiPencairan(Request $request, $id)
    {
        $user = $request->user();

        $request->validate([
            'aksi' => 'required|in:setujui,tolak',
        ]);

        return DB::transaction(function () use ($request, $user, $id) {
            $pencairan = Pencairan::lockForUpdate()->findOrFail($id);

            if ($pencairan->status !== 'menunggu') {
                return response()->json([
                    'success' => false,
                    'message' => 'Pengajuan pencairan ini sudah diproses sebelumnya.',
                ], 422);
            }

            $warga = Warga::lockForUpdate()->findOrFail($pencairan->id_warga);
            $aksi = $request->aksi;

            if ($aksi === 'setujui') {
                if ($warga->total_saldo < $pencairan->nominal_pencairan) {
                    return response()->json([
                        'success' => false,
                        'message' => 'Saldo warga tidak mencukupi untuk disetujui.',
                    ], 422);
                }

                $saldoSesudahnya = (float) $warga->total_saldo - (float) $pencairan->nominal_pencairan;
                $warga->total_saldo = $saldoSesudahnya;
                $warga->save();

                // Catat ke mutasi debit — skema hanya punya
                // saldo_setelah_mutasi.
                MutasiSaldo::create([
                    'id_warga' => $warga->id_pengguna,
                    'id_setoran' => null,
                    'id_pencairan' => $pencairan->id_pencairan,
                    'tipe' => 'debit',
                    'nominal' => $pencairan->nominal_pencairan,
                    'saldo_setelah_mutasi' => $saldoSesudahnya,
                ]);

                $pencairan->status = 'disetujui';
            } else {
                $pencairan->status = 'ditolak';
            }

            $pencairan->id_pengurus_validasi = $user->id_pengguna;
            $pencairan->tanggal_validasi = Carbon::now();
            $pencairan->save();

            $nominalCairFmt = 'Rp ' . number_format((float) $pencairan->nominal_pencairan, 0, ',', '.');
            DB::afterCommit(fn () => app(NotifikasiService::class)->kirimPersonal(
                (int) $pencairan->id_warga,
                'pencairan',
                $aksi === 'setujui' ? 'Klaim Pencairan Disetujui' : 'Klaim Pencairan Ditolak',
                $aksi === 'setujui'
                    ? "Pengajuan pencairan tunai {$nominalCairFmt} telah disetujui. Silakan ambil di posko."
                    : "Pengajuan pencairan {$nominalCairFmt} belum dapat disetujui saat ini.",
                kirimWhatsapp: true,
                pengirim: $user->nama_lengkap ?? 'Pengurus Posko'
            ));

            return response()->json([
                'success' => true,
                'message' => 'Pengajuan pencairan berhasil ' . ($aksi === 'setujui' ? 'disetujui' : 'ditolak') . '.',
                'data' => [
                    'id_pencairan' => $pencairan->id_pencairan,
                    'status' => $pencairan->status,
                ],
            ]);
        });
    }

    /**
     * Menerbitkan Pengumuman baru oleh Pengurus.
     * POST /api/pengumuman atau POST /api/pengurus/pengumuman
     */
    public function buatPengumuman(Request $request)
    {
        $user = $request->user();

        $request->validate([
            'judul' => 'required|string|max:200',
            'isi' => 'required|string',
            'kategori' => 'nullable|string|max:50',
        ]);

        $kategori = Pengumuman::tebakKategori($request->kategori, $request->judul);

        $pengumuman = Pengumuman::create([
            'id_pengurus' => $user->id_pengguna,
            'judul' => $request->judul,
            'kategori' => $kategori,
            'isi' => $request->isi,
            'created_at' => Carbon::now(),
        ]);

        app(NotifikasiService::class)->kirimBroadcast(
            strtolower($kategori),
            $pengumuman->judul,
            $pengumuman->isi,
            'all',
            kirimWhatsappGrup: $request->boolean('kirim_whatsapp', true),
            pengirim: $user->nama_lengkap ?? 'Pengurus Posko'
        );

        return response()->json([
            'success' => true,
            'message' => 'Pengumuman posko berhasil diterbitkan!',
            'data' => [
                'id' => $pengumuman->id_pengumuman,
                'judul' => $pengumuman->judul,
                'kategori' => $pengumuman->kategori,
                'isi' => $pengumuman->isi,
                'tanggal' => Carbon::parse($pengumuman->created_at)->translatedFormat('d M Y'),
                'created_at' => $pengumuman->created_at,
            ],
        ], 201);
    }

    /**
     * Hapus Pengumuman oleh Pengurus
     * DELETE /api/pengumuman/{id} atau DELETE /api/pengurus/pengumuman/{id}
     */
    public function hapusPengumuman(Request $request, $id)
    {
        $p = Pengumuman::find($id);
        if (!$p) {
            return response()->json(['success' => false, 'message' => 'Pengumuman tidak ditemukan.'], 404);
        }

        $p->delete();
        return response()->json([
            'success' => true,
            'message' => 'Pengumuman berhasil dihapus!',
        ]);
    }

    /**
     * Mengambil Pengaturan Pencairan Terkini (Target Minimal, Maksimal per Warga, Kuota, Plafon, & Periode)
     * GET /api/pengurus/pengaturan-pencairan
     */
    public function getPengaturanPencairan(Request $request)
    {
        $aturan = PengaturanPencairan::current();

        // Tanpa baris pengaturan, aturan memang belum ada — kembalikan null
        // agar UI tidak menampilkan angka karangan seolah-olah sudah ditetapkan.
        $targetMinimal = $aturan ? (float) $aturan->target_minimal : null;
        $maksimalPerWarga = $aturan && $aturan->maksimal_per_warga !== null ? (float) $aturan->maksimal_per_warga : null;
        $kuotaWarga = $aturan && $aturan->kuota_warga !== null ? (int) $aturan->kuota_warga : null;
        $maksimalTotalJadwal = $aturan && $aturan->maksimal_total_jadwal !== null ? (float) $aturan->maksimal_total_jadwal : null;
        $catatanAturan = $aturan ? $aturan->catatan_aturan : null;

        $tglMulai = $aturan && $aturan->tanggal_mulai ? Carbon::parse($aturan->tanggal_mulai)->format('Y-m-d') : null;
        $tglSelesai = $aturan && $aturan->tanggal_selesai ? Carbon::parse($aturan->tanggal_selesai)->format('Y-m-d') : null;

        // Hitung real-time pendaftar dan total dana pada periode jadwal ini
        $pencairanQuery = Pencairan::where('id_pengaturan', $aturan ? $aturan->id_pengaturan : 0)
            ->whereIn('status', ['menunggu', 'disetujui']);

        $totalPendaftar = (int) (clone $pencairanQuery)->count();
        $totalDanaTerpakai = (float) (clone $pencairanQuery)->sum('nominal_pencairan');

        $today = Carbon::today();
        $start = Carbon::parse($tglMulai)->startOfDay();
        $end = Carbon::parse($tglSelesai)->endOfDay();
        $isActive = $aturan ? $today->betweenIncluded($start, $end) : false;

        $sisaKuota = $kuotaWarga > 0 ? max(0, $kuotaWarga - $totalPendaftar) : null;
        $sisaPlafon = $maksimalTotalJadwal > 0 ? max(0, $maksimalTotalJadwal - $totalDanaTerpakai) : null;

        return response()->json([
            'success' => true,
            'data' => [
                'id_pengaturan' => $aturan ? $aturan->id_pengaturan : null,
                'target_minimal' => $targetMinimal,
                'maksimal_per_warga' => $maksimalPerWarga,
                'kuota_warga' => $kuotaWarga,
                'maksimal_total_jadwal' => $maksimalTotalJadwal,
                'tanggal_mulai' => $tglMulai,
                'tanggal_selesai' => $tglSelesai,
                'catatan_aturan' => $catatanAturan,
                'is_active' => $isActive,
                'statistik' => [
                    'total_pendaftar' => $totalPendaftar,
                    'kuota_terpakai' => $totalPendaftar,
                    'sisa_kuota' => $sisaKuota,
                    'total_dana_terpakai' => $totalDanaTerpakai,
                    'sisa_plafon_dana' => $sisaPlafon,
                ],
            ],
        ]);
    }

    /**
     * Menyimpan atau Memperbarui Aturan Pengaturan Pencairan oleh Pengurus.
     * POST /api/pengurus/pengaturan-pencairan
     */
    public function simpanPengaturanPencairan(Request $request)
    {
        $user = $request->user();

        $request->validate([
            'id_pengaturan' => 'nullable|integer|exists:pengaturan_pencairan,id_pengaturan',
            'target_minimal' => 'required|numeric|min:5000',
            'maksimal_per_warga' => 'nullable|numeric|min:5000|gte:target_minimal',
            'kuota_warga' => 'nullable|integer|min:1',
            'maksimal_total_jadwal' => 'nullable|numeric|min:5000',
            'tanggal_mulai' => 'required|date',
            'tanggal_selesai' => 'required|date|after_or_equal:tanggal_mulai',
            'catatan_aturan' => 'nullable|string|max:500',
            'buat_pengumuman_otomatis' => 'nullable|boolean',
        ]);

        // Edit jadwal existing → perbarui baris yang id-nya dikirim (kuota &
        // plafon terpakai tidak reset). Tanpa id → jadwal baru.
        $atribut = [
            'id_pengurus' => $user->id_pengguna,
            'target_minimal' => $request->target_minimal,
            'maksimal_per_warga' => $request->maksimal_per_warga,
            'kuota_warga' => $request->kuota_warga,
            'maksimal_total_jadwal' => $request->maksimal_total_jadwal,
            'tanggal_mulai' => $request->tanggal_mulai,
            'tanggal_selesai' => $request->tanggal_selesai,
            'catatan_aturan' => $request->catatan_aturan,
        ];

        if ($request->filled('id_pengaturan')) {
            $aturan = PengaturanPencairan::findOrFail($request->id_pengaturan);
            $aturan->fill($atribut);
            $aturan->save();
        } else {
            $aturan = PengaturanPencairan::create($atribut + ['created_at' => Carbon::now()]);
        }

        // Jika opsi buat pengumuman otomatis dicentang
        if ($request->boolean('buat_pengumuman_otomatis')) {
            $tglMulaiFmt = Carbon::parse($aturan->tanggal_mulai)->translatedFormat('d M Y');
            $tglSelesaiFmt = Carbon::parse($aturan->tanggal_selesai)->translatedFormat('d M Y');
            $maxPerWargaFmt = $aturan->maksimal_per_warga ? 'Rp ' . number_format($aturan->maksimal_per_warga, 0, ',', '.') : 'Sesuai saldo';
            $kuotaFmt = $aturan->kuota_warga ? "{$aturan->kuota_warga} warga" : 'Tidak dibatasi';

            $judulPengumuman = "Jadwal & Aturan Pencairan Kas Posko ({$tglMulaiFmt} - {$tglSelesaiFmt})";
            $isiPengumuman = "Diberitahukan kepada seluruh warga bank sampah Eco Plamo:\n"
                . "Periode pengajuan pencairan saldo kas dibuka mulai {$tglMulaiFmt} s/d {$tglSelesaiFmt}.\n\n"
                . "Ketentuan & Aturan Pencairan:\n"
                . "• Saldo minimal penarikan: Rp " . number_format($aturan->target_minimal, 0, ',', '.') . "\n"
                . "• Batas maksimal per warga: {$maxPerWargaFmt}\n"
                . "• Kuota antrean jadwal ini: {$kuotaFmt}\n"
                . ($aturan->maksimal_total_jadwal ? "• Total plafon kas posko periode ini: Rp " . number_format($aturan->maksimal_total_jadwal, 0, ',', '.') . "\n" : "")
                . ($aturan->catatan_aturan ? "\nCatatan Tambahan: {$aturan->catatan_aturan}\n" : "\n")
                . "Warga yang memenuhi syarat dapat langsung mengajukan klaim melalui aplikasi pada menu Tarik Saldo.";

            Pengumuman::create([
                'id_pengurus' => $user->id_pengguna,
                'judul' => $judulPengumuman,
                'kategori' => 'Agenda',
                'isi' => $isiPengumuman,
                'created_at' => Carbon::now(),
            ]);

            app(NotifikasiService::class)->kirimBroadcast(
                'aturan',
                $judulPengumuman,
                $isiPengumuman,
                'all',
                kirimWhatsappGrup: true,
                pengirim: $user->nama_lengkap ?? 'Pengurus Posko'
            );
        }

        return response()->json([
            'success' => true,
            'message' => 'Aturan pencairan dana berhasil diperbarui' . ($request->boolean('buat_pengumuman_otomatis') ? ' & pengumuman posko diterbitkan!' : '!'),
            'data' => [
                'id_pengaturan' => $aturan->id_pengaturan,
                'target_minimal' => (float) $aturan->target_minimal,
                'maksimal_per_warga' => $aturan->maksimal_per_warga ? (float) $aturan->maksimal_per_warga : null,
                'kuota_warga' => $aturan->kuota_warga ? (int) $aturan->kuota_warga : null,
                'maksimal_total_jadwal' => $aturan->maksimal_total_jadwal ? (float) $aturan->maksimal_total_jadwal : null,
                'tanggal_mulai' => $aturan->tanggal_mulai,
                'tanggal_selesai' => $aturan->tanggal_selesai,
                'catatan_aturan' => $aturan->catatan_aturan,
            ],
        ]);
    }

    /**
     * Laporan rekapitulasi data bulanan untuk pengurus posko.
     * GET /api/pengurus/laporan
     */
    /**
     * Laporan rekapitulasi bulanan pengurus (US-09).
     * GET /api/pengurus/laporan?bulan=&tahun=
     */
    public function laporanRekap(Request $request)
    {
        $bulan = (int) $request->get('bulan', Carbon::now()->month);
        $tahun = (int) $request->get('tahun', Carbon::now()->year);

        return response()->json([
            'success' => true,
            'data' => $this->buildLaporanData($bulan, $tahun),
        ]);
    }

    /**
     * Pengurus mengirim atau mengedit/revisi laporan bulanan ke DLH (US-09).
     * POST /api/pengurus/laporan/kirim
     */
    public function kirimLaporan(Request $request)
    {
        $user = $request->user();
        if (!$user || $user->role !== 'pengurus') {
            return response()->json([
                'success' => false,
                'message' => 'Hanya pengurus yang dapat mengirim laporan ke DLH.',
            ], 403);
        }

        $validator = Validator::make($request->all(), [
            'bulan' => 'required|integer|between:1,12',
            'tahun' => 'required|integer|min:2020',
            'catatan' => 'nullable|string|max:500',
        ]);

        if ($validator->fails()) {
            return response()->json([
                'success' => false,
                'message' => $validator->errors()->first(),
            ], 422);
        }

        $bulan = (int) $request->bulan;
        $tahun = (int) $request->tahun;

        $sistemBerat = round((float) Setoran::where('status', 'disetujui')
            ->whereMonth('tanggal', $bulan)->whereYear('tanggal', $tahun)
            ->sum('total_berat_kg'), 2);
        $sistemNilai = round((float) Setoran::where('status', 'disetujui')
            ->whereMonth('tanggal', $bulan)->whereYear('tanggal', $tahun)
            ->sum('total_nilai_rp'), 2);

        // Total selalu dihitung dari data setoran — input manual dihapus agar
        // angka laporan, verifikasi DLH, dan rincian kategori tidak pernah
        // saling bertentangan.
        $volumeDilaporkan = $sistemBerat;
        $nilaiDilaporkan = $sistemNilai;

        // Kunci baris periode (bila sudah ada) agar dua submit bersamaan
        // tidak sama-sama lolos cek 'diverifikasi'. Index unik (bulan,tahun)
        // menahan insert ganda; pelanggaran diabaikan karena baris telah
        // dibuat request yang menang.
        $sudahDiverifikasi = false;
        $prevStatus = null;
        $gagalSimpan = false;
        DB::transaction(function () use ($bulan, $tahun, $volumeDilaporkan, $nilaiDilaporkan, $request, &$sudahDiverifikasi, &$prevStatus, &$gagalSimpan) {
            $existing = VerifikasiLaporan::where('bulan', $bulan)
                ->where('tahun', $tahun)
                ->lockForUpdate()
                ->first();
            $prevStatus = $existing?->status;
            if ($existing && $existing->status === 'diverifikasi') {
                $sudahDiverifikasi = true;
                return;
            }
            try {
                VerifikasiLaporan::updateOrCreate(
                    ['bulan' => $bulan, 'tahun' => $tahun],
                    [
                        'status' => 'menunggu',
                        'total_volume_kg' => $volumeDilaporkan,
                        'total_insentif_rp' => $nilaiDilaporkan,
                        'catatan' => $request->filled('catatan')
                            ? trim((string) $request->catatan)
                            : 'Laporan diajukan oleh pengurus posko untuk pemeriksaan DLH.',
                        'tanggal_verifikasi' => null,
                        'tanggal_kirim' => Carbon::now(),
                    ]
                );
            } catch (\Illuminate\Database\QueryException $e) {
                // unique(bulan,tahun) dilanggar oleh request bersamaan —
                // jangan klaim sukses; laporkan agar klien bisa mencoba lagi.
                $gagalSimpan = true;
            }
        });

        if ($gagalSimpan) {
            return response()->json([
                'success' => false,
                'message' => 'Laporan gagal disimpan karena permintaan lain sedang memproses periode yang sama. Silakan coba lagi.',
            ], 409);
        }

        if ($sudahDiverifikasi) {
            return response()->json([
                'success' => false,
                'message' => 'Laporan periode ini sudah diverifikasi DLH dan tidak dapat diubah lagi.',
            ], 422);
        }

        $periodeLabel = Carbon::createFromDate($tahun, $bulan, 1)->translatedFormat('F Y');

        return response()->json([
            'success' => true,
            'message' => $prevStatus === 'ditolak'
                ? "Revisi laporan {$periodeLabel} berhasil dikirim ulang ke DLH."
                : "Laporan {$periodeLabel} berhasil dikirim ke DLH.",
            'data' => $this->buildLaporanData($bulan, $tahun),
        ]);
    }

    /**
     * Ekspor Laporan Bulanan Pengurus ke Excel (.xlsx) asli.
     * GET /api/pengurus/download/excel?bulan=&tahun=&token=
     */
    /**
     * Buat signed URL unduhan sementara (10 menit) untuk export laporan,
     * sehingga token Sanctum tidak lagi dibawa di query string.
     * GET /api/pengurus/export-url?type=excel|pdf&bulan=&tahun=
     */
    public function exportUrl(Request $request)
    {
        $routeName = match ($request->query('type')) {
            'excel' => 'export.pengurus.excel',
            'pdf' => 'export.pengurus.pdf',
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
        ], fn ($v) => $v !== null && $v !== '');

        return response()->json([
            'success' => true,
            'data' => [
                'url' => URL::temporarySignedRoute($routeName, now()->addMinutes(10), $params),
            ],
        ]);
    }

    public function exportLaporanExcel(Request $request)
    {
        $user = $this->resolveExportUser($request);
        if (!$user || $user->role !== 'pengurus') {
            return response()->json(['success' => false, 'message' => 'Akses ditolak. Khusus pengurus.'], 403);
        }

        $bulan = (int) $request->get('bulan', Carbon::now()->month);
        $tahun = (int) $request->get('tahun', Carbon::now()->year);
        $data = $this->buildLaporanData($bulan, $tahun);

        $jabatan = (string) ($user->pengurus?->jabatan ?? 'Ketua Posko BSU');
        $xlsxPath = SimpleXlsxExport::generatePengurusReport($data, $user->nama_lengkap, $jabatan);
        $filename = 'laporan-bsu-ecoplamo-' . $tahun . '-' . str_pad((string) $bulan, 2, '0', STR_PAD_LEFT) . '.xlsx';

        return response()->download($xlsxPath, $filename, [
            'Content-Type' => 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
            'Cache-Control' => 'no-store, no-cache',
        ])->deleteFileAfterSend(true);
    }

    /**
     * Ekspor Laporan Rekapitulasi Bulanan Pengurus dalam format PDF siap cetak A4.
     * GET /api/pengurus/download/pdf?bulan=&tahun=&token=
     */
    public function exportLaporanPdf(Request $request)
    {
        $user = $this->resolveExportUser($request);
        if (!$user || $user->role !== 'pengurus') {
            return response('Akses ditolak. Khusus pengurus.', 403);
        }

        $bulan = (int) $request->get('bulan', Carbon::now()->month);
        $tahun = (int) $request->get('tahun', Carbon::now()->year);
        $data = $this->buildLaporanData($bulan, $tahun);

        $ringkasan = $data['ringkasan'];
        $periodeLabel = htmlspecialchars((string) $data['periode']['nama_bulan']);
        $namaPengurus = htmlspecialchars($user->nama_lengkap);
        $jabatan = htmlspecialchars((string) ($user->pengurus?->jabatan ?? 'Ketua Posko BSU'));
        $statusVer = htmlspecialchars((string) $data['status_verifikasi_dlh']['label']);
        $tanggalCetak = Carbon::now()->translatedFormat('d F Y');

        $totalKg = number_format((float) $ringkasan['total_berat_kg'], 2, ',', '.');
        $totalNilai = number_format((float) $ringkasan['total_nilai_rp'], 0, ',', '.');
        $totalCair = number_format((float) $ringkasan['total_pencairan_rp'], 0, ',', '.');

        $rows = '';
        foreach ($data['rincian_kategori'] as $idx => $kat) {
            $no = $idx + 1;
            $nama = htmlspecialchars((string) $kat['nama_kategori']);
            $itemCount = (int) $kat['jumlah_item'];
            $trx = (int) $kat['jumlah_transaksi'];
            $berat = number_format((float) $kat['total_berat_kg'], 2, ',', '.');
            $nilai = number_format((float) $kat['total_nilai_rp'], 0, ',', '.');
            $persen = (int) $kat['persentase'];
            $rows .= "<tr>
                <td class='tc'>{$no}</td>
                <td><strong>{$nama}</strong></td>
                <td class='tr'>{$itemCount} item</td>
                <td class='tr'>{$trx}x</td>
                <td class='tr'>{$berat} Kg ({$persen}%)</td>
                <td class='tr'>Rp {$nilai}</td>
            </tr>";
        }
        if ($rows === '') {
            $rows = "<tr><td colspan='6' class='tc'>Belum ada transaksi setoran pada periode ini.</td></tr>";
        }

        $html = <<<HTML
<!DOCTYPE html>
<html lang="id">
<head>
<meta charset="UTF-8">
<title>Laporan Rekapitulasi BSU - {$periodeLabel}</title>
<style>
  @page { size: A4 portrait; margin: 18mm; }
  * { box-sizing: border-box; }
  body { font-family: 'Plus Jakarta Sans', 'Segoe UI', Arial, sans-serif; color: #111827; font-size: 11pt; line-height: 1.5; margin: 0; padding: 24px; background: #F9FAFB; }
  .toolbar { max-width: 780px; margin: 0 auto 14px auto; display: flex; justify-content: space-between; align-items: center; gap: 12px; }
  .btn-print { background: #005E3F; color: #FFFFFF; border: none; padding: 10px 18px; border-radius: 10px; font-weight: 600; font-size: 13px; cursor: pointer; }
  .sheet { max-width: 780px; margin: 0 auto; background: #FFFFFF; padding: 32px; border: 1px solid #E5E7EB; border-radius: 12px; }
  .kop { border-bottom: 3px double #005E3F; padding-bottom: 12px; margin-bottom: 18px; display: flex; justify-content: space-between; align-items: flex-end; }
  .kop h1 { font-size: 15pt; margin: 0 0 2px 0; color: #005E3F; }
  .kop p { margin: 0; font-size: 9.5pt; color: #414B45; }
  .badge { display: inline-block; padding: 4px 10px; border-radius: 6px; font-size: 9pt; font-weight: 700; background: #E8F7F1; color: #005E3F; border: 1px solid #005E3F; }
  .title { text-align: center; margin: 16px 0; }
  .title h2 { font-size: 13pt; margin: 0; text-decoration: underline; }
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
  .sign-grid { display: grid; grid-template-columns: 1fr 1fr; gap: 36px; margin-top: 28px; text-align: center; }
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
    <span style="font-size:13px;color:#414B45;">Pratinjau Laporan Bulanan BSU — pilih <strong>Save as PDF</strong> pada dialog cetak.</span>
    <button class="btn-print" onclick="window.print()">Cetak / Simpan PDF</button>
  </div>
  <div class="sheet">
    <div class="kop">
      <div>
        <h1>BANK SAMPAH UNIT (BSU) · ECO PLAMO</h1>
        <p>Laporan Rekapitulasi Setoran &amp; Penyerahan Sampah ke DLH</p>
      </div>
      <span class="badge">{$statusVer}</span>
    </div>
    <div class="title">
      <h2>REKAPITULASI BULANAN TABUNGAN SAMPAH</h2>
      <p>Periode: <strong>{$periodeLabel}</strong> · Tanggal Cetak: {$tanggalCetak}</p>
    </div>
    <div class="summary-grid">
      <div class="sum-box">
        <div class="sum-lbl">Total Berat Sampah</div>
        <div class="sum-val">{$totalKg} Kg</div>
      </div>
      <div class="sum-box">
        <div class="sum-lbl">Total Nilai Konversi (1:1)</div>
        <div class="sum-val">Rp {$totalNilai}</div>
      </div>
      <div class="sum-box">
        <div class="sum-lbl">Total Klaim Cair Warga</div>
        <div class="sum-val">Rp {$totalCair}</div>
      </div>
    </div>
    <table>
      <thead>
        <tr>
          <th class="tc" style="width:40px;">No</th>
          <th>Kategori Sampah</th>
          <th class="tr">Jenis Item</th>
          <th class="tr">Setoran</th>
          <th class="tr">Berat (Kg)</th>
          <th class="tr">Nilai Konversi (Rp)</th>
        </tr>
      </thead>
      <tbody>
        {$rows}
        <tr class="total-row">
          <td colspan="4" class="tr">TOTAL PERIODE INI</td>
          <td class="tr">{$totalKg} Kg</td>
          <td class="tr">Rp {$totalNilai}</td>
        </tr>
      </tbody>
    </table>
    <div class="sign-grid">
      <div>
        <p>Disusun oleh,<br>{$jabatan}</p>
        <div class="sign-space"></div>
        <div class="sign-name">{$namaPengurus}</div>
        <div class="sign-sub">Pengurus BSU Eco Plamo</div>
      </div>
      <div>
        <p>Diterima oleh,<br>Petugas Dinas Lingkungan Hidup (DLH)</p>
        <div class="sign-space"></div>
        <div class="sign-name">________________________</div>
        <div class="sign-sub">NIP. ____________________</div>
      </div>
    </div>
  </div>
</body>
</html>
HTML;

        return response($html, 200, ['Content-Type' => 'text/html; charset=UTF-8']);
    }

    private function buildLaporanData(int $bulan, int $tahun): array
    {
        $totalSetoran = Setoran::where('status', 'disetujui')
            ->whereMonth('tanggal', $bulan)
            ->whereYear('tanggal', $tahun)
            ->count();

        $totalKg = round((float) Setoran::where('status', 'disetujui')
            ->whereMonth('tanggal', $bulan)
            ->whereYear('tanggal', $tahun)
            ->sum('total_berat_kg'), 2);

        $totalNilaiRp = round((float) Setoran::where('status', 'disetujui')
            ->whereMonth('tanggal', $bulan)
            ->whereYear('tanggal', $tahun)
            ->sum('total_nilai_rp'), 2);

        $totalPencairan = round((float) Pencairan::whereMonth('tanggal_validasi', $bulan)
            ->whereYear('tanggal_validasi', $tahun)
            ->where('status', 'disetujui')
            ->sum('nominal_pencairan'), 2);

        // Gunakan field 'jenis' untuk konsistensi dengan pill di katalog
        $rincianKategori = DB::table('detail_setoran')
            ->join('setoran', 'detail_setoran.id_setoran', '=', 'setoran.id_setoran')
            ->join('kategori_sampah', 'detail_setoran.id_kategori', '=', 'kategori_sampah.id_kategori')
            ->where('setoran.status', 'disetujui')
            ->whereMonth('setoran.tanggal', $bulan)
            ->whereYear('setoran.tanggal', $tahun)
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
            ->map(function ($row) use ($totalKg) {
                $berat = round((float) $row->total_berat_kg, 2);
                return [
                    'kode' => strtoupper(substr((string) $row->kategori_utama, 0, 3)),
                    'nama_kategori' => $row->kategori_utama,
                    'jumlah_item' => (int) $row->jumlah_item,
                    'jumlah_transaksi' => (int) $row->jumlah_transaksi,
                    'total_berat_kg' => $berat,
                    'total_nilai_rp' => round((float) $row->total_nilai_rp, 2),
                    'persentase' => $totalKg > 0 ? (int) round(($berat / $totalKg) * 100) : 0,
                ];
            })
            ->values()
            ->all();

        $verifikasi = VerifikasiLaporan::where('bulan', $bulan)->where('tahun', $tahun)->first();
        $statusVer = $verifikasi ? $verifikasi->status : 'belum_dikirim';
        $statusLabel = match ($statusVer) {
            'diverifikasi' => 'Terverifikasi DLH',
            'ditolak' => 'Perlu Revisi DLH',
            'menunggu' => 'Menunggu Pemeriksaan DLH',
            default => 'Belum Dikirim ke DLH',
        };

        return [
            'periode' => [
                'bulan' => $bulan,
                'tahun' => $tahun,
                'nama_bulan' => Carbon::createFromDate($tahun, $bulan, 1)->translatedFormat('F Y'),
            ],
            'ringkasan' => [
                'total_transaksi' => $totalSetoran,
                'total_berat_kg' => $totalKg,
                'total_nilai_rp' => $totalNilaiRp,
                'total_pencairan_rp' => $totalPencairan,
            ],
            'rincian_kategori' => $rincianKategori,
            'status_verifikasi_dlh' => [
                'status' => $statusVer,
                'label' => $statusLabel,
                'can_edit' => $statusVer !== 'diverifikasi',
                'total_volume_dilaporkan' => $verifikasi ? (float) $verifikasi->total_volume_kg : $totalKg,
                'total_nilai_dilaporkan' => $verifikasi ? (float) $verifikasi->total_insentif_rp : $totalNilaiRp,
                'catatan' => $verifikasi?->catatan,
                'tanggal_verifikasi' => $verifikasi?->tanggal_verifikasi
                    ? Carbon::parse($verifikasi->tanggal_verifikasi)->translatedFormat('d M Y, H:i')
                    : null,
            ],
        ];
    }
}
