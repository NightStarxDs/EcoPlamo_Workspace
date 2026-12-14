<?php

namespace App\Http\Controllers;

use App\Models\User;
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
use Illuminate\Support\Facades\Validator;
use Laravel\Sanctum\PersonalAccessToken;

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
        // Mapping nama_kategori spesifik ke kategori umum
        $kategoriMapping = [
            'plastik' => 'Plastik',
            'kertas' => 'Kertas',
            'logam' => 'Logam',
            'minyak' => 'Minyak',
            'kardus' => 'Kertas & Kardus',
        ];

        $kategoriStats = DetailSetoran::join('setoran', 'detail_setoran.id_setoran', '=', 'setoran.id_setoran')
            ->join('kategori_sampah', 'detail_setoran.id_kategori', '=', 'kategori_sampah.id_kategori')
            ->where('setoran.status', 'disetujui')
            ->select(
                DB::raw('kategori_sampah.nama_kategori as nama_kategori'),
                DB::raw('SUM(detail_setoran.berat_kg) as total_berat'),
                DB::raw('SUM(detail_setoran.subtotal_rp) as total_rp')
            )
            ->groupBy('kategori_sampah.nama_kategori')
            ->get()
            ->map(function ($item) use ($totalSampahKg, $kategoriMapping) {
                $namaSpesifik = $item->nama_kategori;
                $namaUmum = 'Lainnya';

                // Cari mapping berdasarkan keyword
                foreach ($kategoriMapping as $keyword => $kategoriUmum) {
                    if (str_contains(strtolower($namaSpesifik), $keyword)) {
                        $namaUmum = $kategoriUmum;
                        break;
                    }
                }

                $berat = (float) $item->total_berat;
                $persen = $totalSampahKg > 0 ? round(($berat / $totalSampahKg) * 100, 1) : 0;
                return [
                    'kategori' => $namaUmum,
                    'nama_spesifik' => $namaSpesifik,
                    'total_kg' => $berat,
                    'total_rp' => (float) $item->total_rp,
                    'persentase' => $persen,
                ];
            })
            ->groupBy('kategori')
            ->map(function ($items) {
                // Agregasi item dengan kategori umum yang sama
                $totalKg = $items->sum('total_kg');
                $totalRp = $items->sum('total_rp');
                $namaSpesifikList = $items->pluck('nama_spesifik')->unique()->join(', ');
                return [
                    'kategori' => $items->first()['kategori'],
                    'nama_spesifik' => $namaSpesifikList,
                    'total_kg' => $totalKg,
                    'total_rp' => $totalRp,
                    'persentase' => 0, // akan dihitung ulang nanti
                ];
            })
            ->map(function ($item) use ($totalSampahKg) {
                $item['persentase'] = $totalSampahKg > 0 ? round(($item['total_kg'] / $totalSampahKg) * 100, 1) : 0;
                return $item;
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

        $list = $query->orderByDesc('id_pengguna')->get()->map(function ($w) {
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
        });

        $counts = [
            'menunggu'      => Warga::where('status_verifikasi', 'menunggu')->count(),
            'terverifikasi' => Warga::where('status_verifikasi', 'terverifikasi')->count(),
            'ditolak'       => Warga::where('status_verifikasi', 'ditolak')->count(),
        ];

        return response()->json([
            'success' => true,
            'counts'  => $counts,
            'data'    => $list,
        ]);
    }

    /**
     * Menyetujui pendaftaran warga dan mengkonfirmasi penerimaan uang kas posko.
     * POST /api/pengurus/verifikasi-warga/{id}/setujui
     */
    public function setujuiWarga(Request $request, $id_pengguna)
    {
        $warga = Warga::with('user')->find($id_pengguna);

        if (!$warga) {
            return response()->json([
                'success' => false,
                'message' => 'Data warga tidak ditemukan.',
            ], 404);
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

        $petugas = $request->user();

        $warga->status_verifikasi = 'ditolak';
        $warga->catatan_verifikasi = $request->alasan;
        $warga->verified_at = now();
        $warga->verified_by = $petugas ? $petugas->id_pengguna : null;
        $warga->save();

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
        $wargas = Warga::with(['user', 'setoran'])->get()->map(function ($w) {
            $totalSetoran = $w->setoran->count();
            $totalBerat = (float) $w->setoran->sum('total_berat_kg');
            return [
                'id_warga' => $w->id_pengguna,
                'nama_lengkap' => $w->user ? $w->user->nama_lengkap : 'Warga',
                'no_whatsapp' => $w->user ? $w->user->no_whatsapp : '-',
                'alamat' => $w->alamat ?? '-',
                'total_saldo' => (float) $w->total_saldo,
                'total_setoran' => $totalSetoran,
                'total_berat_kg' => $totalBerat,
                'status_verifikasi' => $w->status_verifikasi ?? 'terverifikasi',
            ];
        });

        return response()->json([
            'success' => true,
            'data' => $wargas,
        ]);
    }

    /**
     * Pencarian warga secara cepat berdasarkan nama / alamat / whatsapp.
     * GET /api/pengurus/warga-search?q=
     */
    public function wargaSearch(Request $request)
    {
        $q = trim((string) $request->get('q', ''));
        if (empty($q)) {
            return response()->json(['success' => true, 'data' => []]);
        }

        $results = Warga::with('user')
            ->whereHas('user', function ($query) use ($q) {
                $query->where('nama_lengkap', 'like', "%{$q}%")
                      ->orWhere('no_whatsapp', 'like', "%{$q}%");
            })
            ->orWhere('alamat', 'like', "%{$q}%")
            ->limit(10)
            ->get()
            ->map(function ($w) {
                return [
                    'id_warga' => $w->id_pengguna,
                    'nama_lengkap' => $w->user ? $w->user->nama_lengkap : 'Warga',
                    'no_whatsapp' => $w->user ? $w->user->no_whatsapp : '-',
                    'alamat' => $w->alamat ?? '-',
                    'total_saldo' => (float) $w->total_saldo,
                ];
            });

        return response()->json([
            'success' => true,
            'data' => $results,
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

        $list = $query->get()->map(function ($s) {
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
                    'nama_kategori' => $d->kategori?->nama_kategori ?? 'Sampah',
                    'berat_kg' => (float) $d->berat_kg,
                    'harga_saat_setor' => (float) $d->harga_saat_setor,
                    'subtotal_rp' => (float) $d->subtotal_rp,
                ])->values(),
            ];
        });

        return response()->json(['success' => true, 'data' => $list]);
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
            app(NotifikasiService::class)->kirimPersonal(
                (int) $setoran->id_warga,
                'setoran',
                $setujui ? 'Setoran Disetujui' : 'Setoran Ditolak',
                $setujui
                    ? "Setoran {$setoran->total_berat_kg} Kg disetujui. Saldo bertambah {$nominalFmt}."
                    : ('Pengajuan setoran ditolak.' . ($setoran->catatan ? " Catatan: {$setoran->catatan}" : '')),
                kirimWhatsapp: true,
                pengirim: $user->nama_lengkap ?? 'Pengurus Posko'
            );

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
            'items.*.id_kategori' => 'required|exists:kategori_sampah,id_kategori',
            'items.*.berat_kg' => 'required|numeric|min:0.1',
        ]);

        return DB::transaction(function () use ($request, $user) {
            $totalBerat = 0.0;
            $totalNilai = 0.0;
            $detailData = [];

            foreach ($request->items as $item) {
                $kategori = KategoriSampah::findOrFail($item['id_kategori']);
                $berat = (float) $item['berat_kg'];
                $subtotal = $berat * (float) $kategori->harga_per_satuan;

                $totalBerat += $berat;
                $totalNilai += $subtotal;

                $detailData[] = [
                    'id_kategori' => $kategori->id_kategori,
                    'berat_kg' => $berat,
                    'subtotal_rp' => $subtotal,
                ];
            }

            $setoran = Setoran::create([
                'id_warga' => $request->id_warga,
                'id_pengurus' => $user->id_pengguna,
                'tanggal' => Carbon::now(),
                'total_berat_kg' => $totalBerat,
                'total_nilai_rp' => $totalNilai,
            ]);

            foreach ($detailData as $d) {
                $d['id_setoran'] = $setoran->id_setoran;
                DetailSetoran::create($d);
            }

            // Tambah saldo warga
            $warga = Warga::findOrFail($request->id_warga);
            $saldoSebelumnya = (float) $warga->total_saldo;
            $saldoSesudahnya = $saldoSebelumnya + $totalNilai;
            $warga->total_saldo = $saldoSesudahnya;
            $warga->save();

            // Catat ke mutasi saldo (kredit)
            MutasiSaldo::create([
                'id_warga' => $warga->id_pengguna,
                'id_setoran' => $setoran->id_setoran,
                'tipe' => 'kredit',
                'nominal' => $totalNilai,
                'saldo_sebelumnya' => $saldoSebelumnya,
                'saldo_sesudahnya' => $saldoSesudahnya,
                'keterangan' => 'Setor Sampah (' . number_format($totalBerat, 1, ',', '.') . ' Kg)',
            ]);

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

        $pencairan = $query->orderByDesc('tanggal_pengajuan')->get()->map(function ($p) {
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
        });

        return response()->json([
            'success' => true,
            'data' => $pencairan,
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
            $pencairan = Pencairan::findOrFail($id);

            if ($pencairan->status !== 'menunggu') {
                return response()->json([
                    'success' => false,
                    'message' => 'Pengajuan pencairan ini sudah diproses sebelumnya.',
                ], 422);
            }

            $warga = Warga::findOrFail($pencairan->id_warga);
            $aksi = $request->aksi;

            if ($aksi === 'setujui') {
                if ($warga->total_saldo < $pencairan->nominal_pencairan) {
                    return response()->json([
                        'success' => false,
                        'message' => 'Saldo warga tidak mencukupi untuk disetujui.',
                    ], 422);
                }

                $saldoSebelumnya = (float) $warga->total_saldo;
                $saldoSesudahnya = $saldoSebelumnya - (float) $pencairan->nominal_pencairan;
                $warga->total_saldo = $saldoSesudahnya;
                $warga->save();

                // Catat ke mutasi debit
                MutasiSaldo::create([
                    'id_warga' => $warga->id_pengguna,
                    'id_pencairan' => $pencairan->id_pencairan,
                    'tipe' => 'debit',
                    'nominal' => $pencairan->nominal_pencairan,
                    'saldo_sebelumnya' => $saldoSebelumnya,
                    'saldo_sesudahnya' => $saldoSesudahnya,
                    'keterangan' => 'Pencairan Saldo Tunai',
                ]);

                $pencairan->status = 'disetujui';
            } else {
                $pencairan->status = 'ditolak';
            }

            $pencairan->id_pengurus_validasi = $user->id_pengguna;
            $pencairan->tanggal_validasi = Carbon::now();
            $pencairan->save();

            $nominalCairFmt = 'Rp ' . number_format((float) $pencairan->nominal_pencairan, 0, ',', '.');
            app(NotifikasiService::class)->kirimPersonal(
                (int) $pencairan->id_warga,
                'pencairan',
                $aksi === 'setujui' ? 'Klaim Pencairan Disetujui' : 'Klaim Pencairan Ditolak',
                $aksi === 'setujui'
                    ? "Pengajuan pencairan tunai {$nominalCairFmt} telah disetujui. Silakan ambil di posko."
                    : "Pengajuan pencairan {$nominalCairFmt} belum dapat disetujui saat ini.",
                kirimWhatsapp: true,
                pengirim: $user->nama_lengkap ?? 'Pengurus Posko'
            );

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

        $kategori = $request->kategori;
        if (empty($kategori)) {
            $lower = strtolower($request->judul);
            if (str_contains($lower, 'jadwal') || str_contains($lower, 'agenda') || str_contains($lower, 'kegiatan') || str_contains($lower, 'pencairan')) {
                $kategori = 'Agenda';
            } elseif (str_contains($lower, 'tips') || str_contains($lower, 'cara') || str_contains($lower, 'edukasi') || str_contains($lower, 'daur ulang')) {
                $kategori = 'Edukasi';
            } else {
                $kategori = 'Pengumuman';
            }
        }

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
        $aturan = PengaturanPencairan::latest('id_pengaturan')->first();

        $targetMinimal = $aturan ? (float) $aturan->target_minimal : 50000.0;
        $maksimalPerWarga = $aturan && $aturan->maksimal_per_warga !== null ? (float) $aturan->maksimal_per_warga : 200000.0;
        $kuotaWarga = $aturan && $aturan->kuota_warga !== null ? (int) $aturan->kuota_warga : 25;
        $maksimalTotalJadwal = $aturan && $aturan->maksimal_total_jadwal !== null ? (float) $aturan->maksimal_total_jadwal : 2500000.0;
        $catatanAturan = $aturan ? $aturan->catatan_aturan : null;

        $tglMulai = $aturan && $aturan->tanggal_mulai ? Carbon::parse($aturan->tanggal_mulai)->format('Y-m-d') : Carbon::now()->startOfMonth()->format('Y-m-d');
        $tglSelesai = $aturan && $aturan->tanggal_selesai ? Carbon::parse($aturan->tanggal_selesai)->format('Y-m-d') : Carbon::now()->endOfMonth()->format('Y-m-d');

        // Hitung real-time pendaftar dan total dana pada periode jadwal ini
        $pencairanQuery = Pencairan::where('id_pengaturan', $aturan ? $aturan->id_pengaturan : 0)
            ->whereIn('status', ['menunggu', 'disetujui']);

        $totalPendaftar = (int) (clone $pencairanQuery)->count();
        $totalDanaTerpakai = (float) (clone $pencairanQuery)->sum('nominal_pencairan');

        $today = Carbon::today();
        $start = Carbon::parse($tglMulai)->startOfDay();
        $end = Carbon::parse($tglSelesai)->endOfDay();
        $isActive = $today->betweenIncluded($start, $end);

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
            'target_minimal' => 'required|numeric|min:5000',
            'maksimal_per_warga' => 'nullable|numeric|min:5000',
            'kuota_warga' => 'nullable|integer|min:1',
            'maksimal_total_jadwal' => 'nullable|numeric|min:5000',
            'tanggal_mulai' => 'nullable|date',
            'tanggal_selesai' => 'nullable|date',
            'catatan_aturan' => 'nullable|string|max:500',
            'buat_pengumuman_otomatis' => 'nullable|boolean',
        ]);

        $aturan = PengaturanPencairan::create([
            'id_pengurus' => $user->id_pengguna,
            'target_minimal' => $request->target_minimal,
            'maksimal_per_warga' => $request->maksimal_per_warga,
            'kuota_warga' => $request->kuota_warga,
            'maksimal_total_jadwal' => $request->maksimal_total_jadwal,
            'tanggal_mulai' => $request->tanggal_mulai ?? Carbon::now(),
            'tanggal_selesai' => $request->tanggal_selesai ?? Carbon::now()->endOfMonth(),
            'catatan_aturan' => $request->catatan_aturan,
            'created_at' => Carbon::now(),
        ]);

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
            'total_volume_kg' => 'nullable|numeric|min:0',
            'total_insentif_rp' => 'nullable|numeric|min:0',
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

        $existing = VerifikasiLaporan::where('bulan', $bulan)->where('tahun', $tahun)->first();
        if ($existing && $existing->status === 'diverifikasi') {
            return response()->json([
                'success' => false,
                'message' => 'Laporan periode ini sudah diverifikasi DLH dan tidak dapat diubah lagi.',
            ], 422);
        }

        $sistemBerat = round((float) Setoran::whereMonth('tanggal', $bulan)->whereYear('tanggal', $tahun)->sum('total_berat_kg'), 2);
        $sistemNilai = round((float) Setoran::whereMonth('tanggal', $bulan)->whereYear('tanggal', $tahun)->sum('total_nilai_rp'), 2);

        $volumeDilaporkan = $request->filled('total_volume_kg') ? round((float) $request->total_volume_kg, 2) : $sistemBerat;
        $nilaiDilaporkan = $request->filled('total_insentif_rp') ? round((float) $request->total_insentif_rp, 2) : $sistemNilai;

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
            ]
        );

        $periodeLabel = Carbon::createFromDate($tahun, $bulan, 1)->translatedFormat('F Y');

        return response()->json([
            'success' => true,
            'message' => $existing && $existing->status === 'ditolak'
                ? "Revisi laporan {$periodeLabel} berhasil dikirim ulang ke DLH."
                : "Laporan {$periodeLabel} berhasil dikirim ke DLH.",
            'data' => $this->buildLaporanData($bulan, $tahun),
        ]);
    }

    /**
     * Ekspor Laporan Bulanan Pengurus ke Excel (.xlsx) asli.
     * GET /api/pengurus/download/excel?bulan=&tahun=&token=
     */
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

        // Mapping nama_kategori spesifik ke kategori umum
        $kategoriMapping = [
            'plastik' => 'Plastik',
            'kertas' => 'Kertas',
            'logam' => 'Logam',
            'minyak' => 'Minyak',
            'kardus' => 'Kertas & Kardus',
        ];

        $rincianKategoriRaw = DB::table('detail_setoran')
            ->join('setoran', 'detail_setoran.id_setoran', '=', 'setoran.id_setoran')
            ->join('kategori_sampah', 'detail_setoran.id_kategori', '=', 'kategori_sampah.id_kategori')
            ->where('setoran.status', 'disetujui')
            ->whereMonth('setoran.tanggal', $bulan)
            ->whereYear('setoran.tanggal', $tahun)
            ->select(
                DB::raw("COALESCE(NULLIF(TRIM(kategori_sampah.nama_kategori), ''), 'Lainnya') as kategori_utama"),
                DB::raw('COUNT(DISTINCT detail_setoran.id_setoran) as jumlah_transaksi'),
                DB::raw('COUNT(DISTINCT kategori_sampah.id_kategori) as jumlah_item'),
                DB::raw('SUM(detail_setoran.berat_kg) as total_berat_kg'),
                DB::raw('SUM(detail_setoran.subtotal_rp) as total_nilai_rp')
            )
            ->groupBy('kategori_utama')
            ->orderByDesc('total_berat_kg')
            ->get();

        // Map ke kategori umum dan agregasi
        $rincianKategoriGrouped = $rincianKategoriRaw->map(function ($row) use ($kategoriMapping) {
            $namaSpesifik = $row->kategori_utama;
            $namaUmum = 'Lainnya';

            // Cari mapping berdasarkan keyword
            foreach ($kategoriMapping as $keyword => $kategoriUmum) {
                if (str_contains(strtolower($namaSpesifik), $keyword)) {
                    $namaUmum = $kategoriUmum;
                    break;
                }
            }

            return [
                'kategori_utama' => $namaUmum,
                'nama_spesifik' => $namaSpesifik,
                'jumlah_transaksi' => (int) $row->jumlah_transaksi,
                'jumlah_item' => (int) $row->jumlah_item,
                'total_berat_kg' => (float) $row->total_berat_kg,
                'total_nilai_rp' => (float) $row->total_nilai_rp,
            ];
        })
        ->groupBy('kategori_utama')
        ->map(function ($items) {
            // Agregasi item dengan kategori umum yang sama
            $totalBerat = $items->sum('total_berat_kg');
            $totalNilai = $items->sum('total_nilai_rp');
            $totalTransaksi = $items->sum('jumlah_transaksi');
            $totalItem = $items->sum('jumlah_item');
            $namaSpesifikList = $items->pluck('nama_spesifik')->unique()->join(', ');
            return [
                'kategori_utama' => $items->first()['kategori_utama'],
                'nama_spesifik' => $namaSpesifikList,
                'jumlah_transaksi' => $totalTransaksi,
                'jumlah_item' => $totalItem,
                'total_berat_kg' => $totalBerat,
                'total_nilai_rp' => $totalNilai,
            ];
        })
        ->values();

        $rincianKategori = $rincianKategoriGrouped->map(function ($row) use ($totalKg) {
            $berat = round((float) $row->total_berat_kg, 2);
            return [
                'kode' => strtoupper(substr((string) $row->kategori_utama, 0, 3)),
                'nama_kategori' => $row['kategori_utama'],
                'nama_spesifik' => $row['nama_spesifik'],
                'jumlah_item' => (int) $row->jumlah_item,
                'jumlah_transaksi' => (int) $row->jumlah_transaksi,
                'total_berat_kg' => $berat,
                'total_nilai_rp' => round((float) $row->total_nilai_rp, 2),
                'persentase' => $totalKg > 0 ? (int) round(($berat / $totalKg) * 100) : 0,
            ];
        })->values()->all();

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

    private function resolveExportUser(Request $request)
    {
        if ($request->user()) {
            return $request->user();
        }
        $plainToken = $request->query('token');
        if (!$plainToken) {
            return null;
        }
        return PersonalAccessToken::findToken($plainToken)?->tokenable;
    }
}
