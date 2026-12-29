<?php

namespace App\Http\Controllers;

use App\Models\Warga;
use App\Models\Setoran;
use App\Models\DetailSetoran;
use App\Models\KategoriSampah;
use App\Models\Pencairan;
use App\Models\PengaturanPencairan;
use App\Models\Pengumuman;
use Illuminate\Http\Request;
use App\Services\NotifikasiService;
use Carbon\Carbon;
use Illuminate\Support\Facades\DB;

class WargaController extends Controller
{
    /**
     * Gate verifikasi: warga harus berstatus 'terverifikasi' untuk mengakses
     * fitur (dashboard, setoran, pencairan, mutasi). Status 'menunggu' dan
     * 'ditolak' diblokir di sini — login tetap diizinkan agar warga bisa
     * melihat status pendaftaran & QR registrasinya.
     */
    private function verificationGate(Warga $warga)
    {
        $status = $warga->status_verifikasi ?? 'menunggu';
        if ($status === 'terverifikasi') {
            return null;
        }
        if ($status === 'ditolak') {
            return response()->json([
                'success' => false,
                'code'    => 'rejected',
                'message' => 'Pendaftaran Anda ditolak oleh pengurus: ' . ($warga->catatan_verifikasi ?? 'Data tidak sesuai.'),
            ], 403);
        }
        return response()->json([
            'success' => false,
            'code'    => 'pending_verification',
            'message' => 'Akun Anda masih menunggu verifikasi oleh pengurus. Tunjukkan QR registrasi Anda di posko.',
        ], 403);
    }

    /**
     * Mengambil seluruh data real-time dashboard warga dari database.
     */
    public function dashboard(Request $request)
    {
        $user = $request->user();
        $warga = $user->warga;

        if (!$warga) {
            return response()->json([
                'success' => false,
                'message' => 'Profil warga tidak ditemukan.',
            ], 404);
        }

        if ($gate = $this->verificationGate($warga)) {
            return $gate;
        }

        // 1. Saldo & Target Pencairan
        $saldo = (float) $warga->total_saldo;
        $pengaturan = PengaturanPencairan::current();
        $minPencairan = $pengaturan ? (float) $pengaturan->target_minimal : 50000;
        $nextRedeem = $pengaturan && $pengaturan->tanggal_selesai 
            ? Carbon::parse($pengaturan->tanggal_selesai)->translatedFormat('d F Y')
            : Carbon::now()->endOfMonth()->translatedFormat('d F Y');

        // 2. Statistik Kontribusi (hanya setoran berstatus disetujui)
        $totalSampahKg = (float) Setoran::where('id_warga', $warga->id_pengguna)
            ->where('status', 'disetujui')
            ->sum('total_berat_kg');
        $totalDicairkan = (float) Pencairan::where('id_warga', $warga->id_pengguna)
            ->where('status', 'disetujui')
            ->sum('nominal_pencairan');
        $jumlahSetoran = Setoran::where('id_warga', $warga->id_pengguna)
            ->where('status', 'disetujui')
            ->count();
        $setoranMenunggu = Setoran::where('id_warga', $warga->id_pengguna)
            ->where('status', 'menunggu')
            ->count();

        // Hitung peringkat warga berdasarkan total sampah yang disetor & disetujui
        $rankings = Setoran::where('status', 'disetujui')
            ->select('id_warga', DB::raw('SUM(total_berat_kg) as total_kg'))
            ->groupBy('id_warga')
            ->orderByDesc('total_kg')
            ->pluck('id_warga')
            ->toArray();
        $rankIndex = array_search($warga->id_pengguna, $rankings);
        $peringkat = $rankIndex !== false ? '#' . ($rankIndex + 1) : '—';

        // 3. Aktivitas Terakhir (Setoran disetujui)
        $setorans = Setoran::with(['details.kategori'])
            ->where('id_warga', $warga->id_pengguna)
            ->where('status', 'disetujui')
            ->orderByDesc('tanggal')
            ->orderByDesc('id_setoran')
            ->limit(5)
            ->get();

        $aktivitas = [];
        foreach ($setorans as $s) {
            $firstDetail = $s->details->first();
            $kategoriNama = $firstDetail && $firstDetail->kategori 
                ? $firstDetail->kategori->nama_kategori 
                : 'Sampah Daur Ulang';

            if ($s->details->count() > 1) {
                $kategoriNama .= ' & Campuran';
            }

            $aktivitas[] = [
                'id_setoran' => $s->id_setoran,
                'title' => $kategoriNama,
                'weight' => number_format($s->total_berat_kg, 1, ',', '.') . ' Kg',
                'date' => Carbon::parse($s->tanggal)->translatedFormat('d M'),
                'nominal' => '+Rp ' . number_format($s->total_nilai_rp, 0, ',', '.'),
                'icon' => $this->getCategoryIcon($kategoriNama),
                'jenis' => $firstDetail && $firstDetail->kategori
                    ? $firstDetail->kategori->jenis
                    : null,
            ];
        }

        // 4. Klasemen / Leaderboard (Top Warga dari setoran disetujui)
        $topWargaQuery = Setoran::where('status', 'disetujui')
            ->select('id_warga', DB::raw('SUM(total_berat_kg) as total_kg'), DB::raw('SUM(total_nilai_rp) as total_rp'))
            ->groupBy('id_warga')
            ->orderByDesc('total_kg')
            ->limit(5)
            ->get();

        $klasemen = [];
        $rank = 1;
        foreach ($topWargaQuery as $item) {
            $wargaItem = Warga::with('user')->find($item->id_warga);
            if ($wargaItem && $wargaItem->user) {
                $klasemen[] = [
                    'rank' => $rank++,
                    'nama' => $wargaItem->user->nama_lengkap,
                    'blok' => $wargaItem->alamat ?? '—',
                    'total_kg' => (float) $item->total_kg,
                    'total_rp' => (float) $item->total_rp,
                    'is_current_user' => $wargaItem->id_pengguna === $warga->id_pengguna,
                ];
            }
        }

        // 5. Pengumuman
        $pengumuman = Pengumuman::orderByDesc('created_at')->limit(3)->get()->map(function ($p) {
            return [
                'id' => $p->id_pengumuman,
                'judul' => $p->judul,
                'isi' => $p->isi,
                'tanggal' => Carbon::parse($p->created_at)->translatedFormat('d M Y'),
            ];
        });

        // 6. Status Pencairan (cek apakah ada yang sedang diproses)
        $pencairanMenunggu = Pencairan::where('id_warga', $warga->id_pengguna)
            ->where('status', 'menunggu')
            ->latest('id_pencairan')
            ->first();

        $statusPencairan = null;
        if ($pencairanMenunggu) {
            $statusPencairan = [
                'id_pencairan' => $pencairanMenunggu->id_pencairan,
                'nominal' => (float) $pencairanMenunggu->nominal_pencairan,
                'status' => 'menunggu',
                'tanggal_pengajuan' => Carbon::parse($pencairanMenunggu->tanggal_pengajuan)->translatedFormat('d M Y, H:i'),
            ];
        }

        return response()->json([
            'success' => true,
            'data' => [
                'user' => [
                    'id_pengguna' => $user->id_pengguna,
                    'nama_lengkap' => $user->nama_lengkap,
                    'no_whatsapp' => $user->no_whatsapp,
                    'alamat' => $warga->alamat,
                ],
                'saldo' => $saldo,
                'min_pencairan' => $minPencairan,
                'next_redeem' => $nextRedeem,
                'kontribusi' => [
                    'total_sampah_kg' => $totalSampahKg,
                    'total_dicairkan_rp' => $totalDicairkan,
                    'jumlah_setoran' => $jumlahSetoran,
                    'peringkat' => $peringkat,
                ],
                'aktivitas' => $aktivitas,
                'klasemen' => $klasemen,
                'pengumuman' => $pengumuman,
                'pencairan_menunggu' => $statusPencairan,
                'setoran_menunggu' => $setoranMenunggu,
                'pengaturan_pencairan' => [
                    'min_pencairan' => $minPencairan,
                    'maksimal_per_warga' => $pengaturan && $pengaturan->maksimal_per_warga ? (float) $pengaturan->maksimal_per_warga : null,
                    'kuota_warga' => $pengaturan && $pengaturan->kuota_warga ? (int) $pengaturan->kuota_warga : null,
                    'maksimal_total_jadwal' => $pengaturan && $pengaturan->maksimal_total_jadwal ? (float) $pengaturan->maksimal_total_jadwal : null,
                    'tanggal_mulai' => $pengaturan ? Carbon::parse($pengaturan->tanggal_mulai)->format('Y-m-d') : null,
                    'tanggal_selesai' => $pengaturan ? Carbon::parse($pengaturan->tanggal_selesai)->format('Y-m-d') : null,
                    'is_active' => $pengaturan ? Carbon::today()->betweenIncluded(Carbon::parse($pengaturan->tanggal_mulai)->startOfDay(), Carbon::parse($pengaturan->tanggal_selesai)->endOfDay()) : false,
                    'catatan_aturan' => $pengaturan ? $pengaturan->catatan_aturan : null,
                ],
            ],
        ]);
    }

    /**
     * Daftar riwayat pengajuan setoran sampah milik warga (US-04).
     * GET /api/warga/setoran
     */
    public function riwayatSetoran(Request $request)
    {
        $warga = $request->user()->warga;
        if (!$warga) {
            return response()->json(['success' => false, 'message' => 'Profil warga tidak ditemukan.'], 404);
        }
        if ($gate = $this->verificationGate($warga)) {
            return $gate;
        }

        $status = $request->query('status');

        $query = Setoran::with(['details.kategori'])
            ->where('id_warga', $warga->id_pengguna);
        if ($status && in_array($status, ['menunggu', 'disetujui', 'ditolak'], true)) {
            $query->where('status', $status);
        }
        $query->orderByDesc('id_setoran');

        $counts = [
            'menunggu'   => Setoran::where('id_warga', $warga->id_pengguna)->where('status', 'menunggu')->count(),
            'disetujui'  => Setoran::where('id_warga', $warga->id_pengguna)->where('status', 'disetujui')->count(),
            'ditolak'    => Setoran::where('id_warga', $warga->id_pengguna)->where('status', 'ditolak')->count(),
        ];

        $mapSetoran = function ($s) {
            return [
                'id_setoran' => $s->id_setoran,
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
        };

        $meta = null;
        $ringkasan = null;
        if ($request->query->has('page')) {
            $ringkasan = [
                'total' => (clone $query)->count(),
                'total_berat_kg' => (float) (clone $query)->sum('total_berat_kg'),
                'total_nilai_rp' => (float) (clone $query)->sum('total_nilai_rp'),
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
            'counts' => $counts,
            'data' => $list,
            'meta' => $meta,
            'ringkasan' => $ringkasan,
        ]);
    }

    /**
     * Warga mengajukan penyetoran sampah (status awal: menunggu validasi pengurus) (US-04).
     * POST /api/warga/setoran
     */
    public function ajukanSetoran(Request $request)
    {
        $user = $request->user();
        $warga = $user->warga;
        if (!$warga) {
            return response()->json(['success' => false, 'message' => 'Profil warga tidak ditemukan.'], 404);
        }

        if ($gate = $this->verificationGate($warga)) {
            return $gate;
        }

        $request->validate([
            'items' => 'required|array|min:1',
            'items.*.id_kategori' => 'required|exists:kategori_sampah,id_kategori,status,aktif',
            'items.*.berat_kg' => 'required|numeric|min:0.1',
            'catatan' => 'nullable|string|max:500',
        ]);

        return DB::transaction(function () use ($request, $warga, $user) {
            $totalBerat = 0.0;
            $totalNilai = 0.0;
            $detailData = [];

            foreach ($request->items as $item) {
                $kategori = KategoriSampah::findOrFail($item['id_kategori']);
                $berat = round((float) $item['berat_kg'], 2);
                $harga = (float) $kategori->harga_per_kg;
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

            $setoran = Setoran::create([
                'id_warga' => $warga->id_pengguna,
                'id_pengurus' => null,
                'tanggal' => Carbon::now()->toDateString(),
                'total_berat_kg' => round($totalBerat, 2),
                'total_nilai_rp' => round($totalNilai, 2),
                'status' => 'menunggu',
                'catatan' => $request->catatan,
            ]);

            foreach ($detailData as $d) {
                $d['id_setoran'] = $setoran->id_setoran;
                DetailSetoran::create($d);
            }

            DB::afterCommit(fn () => app(NotifikasiService::class)->kirimBroadcast(
                'setoran',
                'Pengajuan Setoran Baru',
                "{$user->nama_lengkap} mengajukan setoran sampah ({$setoran->total_berat_kg} Kg).",
                'pengurus',
                kirimWhatsappGrup: false
            ));

            return response()->json([
                'success' => true,
                'message' => 'Pengajuan setoran berhasil dikirim! Bawa sampah ke posko untuk divalidasi pengurus.',
                'data' => [
                    'id_setoran' => $setoran->id_setoran,
                    'status' => 'menunggu',
                    'total_berat_kg' => $setoran->total_berat_kg,
                    'total_nilai_rp' => $setoran->total_nilai_rp,
                ],
            ], 201);
        });
    }

    /**
     * Mengajukan pencairan saldo tunai warga.
     */
    public function ajukanPencairan(Request $request)
    {
        $user = $request->user();
        $warga = $user->warga;

        if (!$warga) {
            return response()->json(['success' => false, 'message' => 'Profil warga tidak ditemukan.'], 404);
        }
        if ($gate = $this->verificationGate($warga)) {
            return $gate;
        }

        return DB::transaction(function () use ($request, $warga, $user) {
            // Kunci baris warga agar cek-then-write (pending, kuota, plafon,
            // saldo) tidak bisa dilewati dua request bersamaan.
            $warga = Warga::lockForUpdate()->findOrFail($warga->id_pengguna);

            // Cek apakah ada pencairan yang masih menunggu persetujuan
            $pencairanMenunggu = Pencairan::where('id_warga', $warga->id_pengguna)
                ->where('status', 'menunggu')
                ->first();

            if ($pencairanMenunggu) {
                return response()->json([
                    'success' => false,
                    'message' => 'Anda masih memiliki pengajuan pencairan yang sedang diproses (Rp ' . number_format($pencairanMenunggu->nominal_pencairan, 0, ',', '.') . '). Harap tunggu hingga pengajuan sebelumnya disetujui atau ditolak.',
                ], 422);
            }

            $pengaturan = PengaturanPencairan::current();
            if (!$pengaturan) {
                return response()->json([
                    'success' => false,
                    'message' => 'Pengaturan jadwal pencairan belum ditetapkan oleh pengurus.',
                ], 422);
            }

            // Kunci baris pengaturan agar cek kuota & plafon tidak bisa
            // dilewati dua request dari warga berbeda secara bersamaan.
            $pengaturan = PengaturanPencairan::whereKey($pengaturan->id_pengaturan)
                ->lockForUpdate()
                ->first();

            // Cek periode jadwal pencairan
            $today = Carbon::today();
            $start = Carbon::parse($pengaturan->tanggal_mulai)->startOfDay();
            $end = Carbon::parse($pengaturan->tanggal_selesai)->endOfDay();
            if (!$today->betweenIncluded($start, $end)) {
                $mulaiFmt = Carbon::parse($pengaturan->tanggal_mulai)->translatedFormat('d M Y');
                $selesaiFmt = Carbon::parse($pengaturan->tanggal_selesai)->translatedFormat('d M Y');
                return response()->json([
                    'success' => false,
                    'message' => "Pengajuan pencairan saat ini sedang ditutup. Jadwal aktif dibuka pada periode {$mulaiFmt} s/d {$selesaiFmt}.",
                ], 422);
            }

            $minPencairan = (float) $pengaturan->target_minimal;
            $maxPerWarga = $pengaturan->maksimal_per_warga ? (float) $pengaturan->maksimal_per_warga : null;

            $request->validate([
                'nominal' => 'required|numeric|min:' . $minPencairan,
            ], [
                'nominal.required' => 'Nominal pencairan wajib diisi.',
                'nominal.min' => 'Nominal pencairan minimal Rp ' . number_format($minPencairan, 0, ',', '.'),
            ]);

            $nominal = (float) $request->nominal;

            if ($warga->total_saldo < $nominal) {
                return response()->json([
                    'success' => false,
                    'message' => 'Saldo Anda (Rp ' . number_format($warga->total_saldo, 0, ',', '.') . ') tidak mencukupi untuk mencairkan Rp ' . number_format($nominal, 0, ',', '.'),
                ], 422);
            }

            // Cek batas maksimal per warga
            if ($maxPerWarga !== null && $nominal > $maxPerWarga) {
                return response()->json([
                    'success' => false,
                    'message' => 'Batas maksimal pencairan per warga untuk jadwal ini adalah Rp ' . number_format($maxPerWarga, 0, ',', '.') . '. Anda dapat mencairkan kembali pada jadwal berikutnya.',
                ], 422);
            }

            // Cek kuota pendaftar warga dalam jadwal ini
            if ($pengaturan->kuota_warga !== null && $pengaturan->kuota_warga > 0) {
                $totalPendaftar = Pencairan::where('id_pengaturan', $pengaturan->id_pengaturan)
                    ->whereIn('status', ['menunggu', 'disetujui'])
                    ->count();

                if ($totalPendaftar >= $pengaturan->kuota_warga) {
                    return response()->json([
                        'success' => false,
                        'message' => "Mohon maaf, kuota pencairan untuk jadwal ini telah penuh ({$pengaturan->kuota_warga} warga). Silakan ajukan pada periode jadwal berikutnya.",
                    ], 422);
                }
            }

            // Cek batas maksimal total dana pencairan jadwal ini (plafon kas posko)
            if ($pengaturan->maksimal_total_jadwal !== null && $pengaturan->maksimal_total_jadwal > 0) {
                $totalDanaTerpakai = (float) Pencairan::where('id_pengaturan', $pengaturan->id_pengaturan)
                    ->whereIn('status', ['menunggu', 'disetujui'])
                    ->sum('nominal_pencairan');

                $sisaPlafon = $pengaturan->maksimal_total_jadwal - $totalDanaTerpakai;
                if ($sisaPlafon <= 0 || $nominal > $sisaPlafon) {
                    return response()->json([
                        'success' => false,
                        'message' => 'Plafon total dana kas posko untuk jadwal ini telah tercapai (sisa kuota dana Rp ' . number_format(max(0, $sisaPlafon), 0, ',', '.') . '). Silakan ajukan nominal lebih kecil atau nantikan jadwal berikutnya.',
                    ], 422);
                }
            }

            $pencairan = Pencairan::create([
                'id_warga' => $warga->id_pengguna,
                'id_pengaturan' => $pengaturan->id_pengaturan,
                'nominal_pencairan' => $request->nominal,
                'status' => 'menunggu',
                'tanggal_pengajuan' => Carbon::now(),
            ]);

            // Notifikasi dikirim setelah commit agar HTTP gateway tidak
            // menahan lock baris warga.
            DB::afterCommit(function () use ($user, $request) {
                $nominalFmt = 'Rp ' . number_format((float) $request->nominal, 0, ',', '.');
                app(NotifikasiService::class)->kirimBroadcast(
                    'pencairan',
                    'Pengajuan Pencairan Baru',
                    "{$user->nama_lengkap} mengajukan klaim tunai sebesar {$nominalFmt}.",
                    'pengurus',
                    kirimWhatsappGrup: false
                );
            });

            return response()->json([
                'success' => true,
                'message' => 'Pengajuan pencairan tunai berhasil dikirim! Menunggu persetujuan pengurus.',
                'data' => $pencairan,
            ], 201);
        });
    }

    /**
     * Mengambil riwayat mutasi saldo (buku kas/ledger) warga.
     */
    public function mutasiSaldo(Request $request)
    {
        $user = $request->user();
        $warga = $user->warga;

        if (!$warga) {
            return response()->json(['success' => false, 'message' => 'Profil warga tidak ditemukan.'], 404);
        }
        if ($gate = $this->verificationGate($warga)) {
            return $gate;
        }

        $tipe = $request->query('tipe');

        $baseQuery = \App\Models\MutasiSaldo::where('id_warga', $warga->id_pengguna);

        $stats = (clone $baseQuery)
            ->selectRaw('tipe, COUNT(*) as cnt, COALESCE(SUM(nominal), 0) as total')
            ->groupBy('tipe')
            ->get();
        $counts = ['kredit' => 0, 'debit' => 0];
        $totals = ['kredit' => 0.0, 'debit' => 0.0];
        foreach ($stats as $st) {
            $counts[$st->tipe] = (int) $st->cnt;
            $totals[$st->tipe] = (float) $st->total;
        }
        $counts['semua'] = $counts['kredit'] + $counts['debit'];

        $query = (clone $baseQuery)
            ->with(['setoran.details.kategori', 'pencairan']);
        if ($tipe && in_array($tipe, ['kredit', 'debit'], true)) {
            $query->where('tipe', $tipe);
        }
        $query->orderByDesc('id_mutasi');

        $mapMutasi = function ($m) {
            $keterangan = 'Transaksi';
            if ($m->tipe === 'kredit' && $m->setoran) {
                $kategoriNames = $m->setoran->details->map(fn($d) => $d->kategori->nama_kategori ?? 'Sampah')->join(', ');
                $keterangan = 'Setoran Sampah (' . ($kategoriNames ?: 'Sampah Daur Ulang') . ')';
            } elseif ($m->tipe === 'debit' && $m->pencairan) {
                $keterangan = 'Pencairan Saldo Tunai (' . ucfirst($m->pencairan->status) . ')';
            }

            return [
                'id_mutasi' => $m->id_mutasi,
                'tipe' => $m->tipe,
                'nominal' => (float) $m->nominal,
                'saldo_setelah' => (float) $m->saldo_setelah_mutasi,
                'keterangan' => $keterangan,
                'tanggal' => Carbon::parse($m->created_at)->translatedFormat('d M Y, H:i'),
                'created_at' => $m->created_at,
            ];
        };

        $meta = null;
        if ($request->query->has('page')) {
            $perPage = min(50, max(1, (int) $request->query('per_page', 20)));
            $page = max(1, (int) $request->query('page'));
            $paginator = $query->paginate($perPage, ['*'], 'page', $page);
            $mutasi = collect($paginator->items())->map($mapMutasi)->values();
            $meta = [
                'page' => $paginator->currentPage(),
                'per_page' => $paginator->perPage(),
                'total' => $paginator->total(),
                'has_more' => $paginator->hasMorePages(),
            ];
        } else {
            $mutasi = $query->limit(200)->get()->map($mapMutasi)->values();
        }

        return response()->json([
            'success' => true,
            'saldo_sekarang' => (float) $warga->total_saldo,
            'counts' => $counts,
            'total_masuk' => $totals['kredit'],
            'total_keluar' => $totals['debit'],
            'data' => $mutasi,
            'meta' => $meta,
        ]);
    }

    /**
     * Petakan nama kategori sampah ke nama icon Material yang spesifik.
     * Nama icon dikonversi ke IconData di sisi Flutter
     * (lihat lib/utils/kategori_icon.dart) — jaga agar keduanya sinkron.
     */
    private function getCategoryIcon(string $name): string
    {
        $n = strtolower($name);
        return match (true) {
            str_contains($n, 'gelas')                    => 'local_cafe_outlined',
            str_contains($n, 'tutup')                    => 'local_drink_outlined',
            str_contains($n, 'botol')                    => 'local_drink_outlined',
            str_contains($n, 'ember')                    => 'delete_sweep_outlined',
            str_contains($n, 'asoy') || str_contains($n, 'kantong') || str_contains($n, 'kresek') => 'shopping_bag_outlined',
            str_contains($n, 'hdpe')                     => 'production_quantity_limits_outlined',
            str_contains($n, 'kaset') || str_contains($n, ' cd') => 'album_outlined',
            str_contains($n, 'kaleng') || str_contains($n, 'alka') => 'local_bar_outlined',
            str_contains($n, 'alum') || str_contains($n, 'panci') || str_contains($n, 'dapur') => 'soup_kitchen',
            str_contains($n, 'besi')                     => 'hardware_outlined',
            str_contains($n, 'kardus') || str_contains($n, 'dus') => 'inventory_2_outlined',
            str_contains($n, 'buku')                     => 'menu_book_outlined',
            str_contains($n, 'koran')                    => 'newspaper_outlined',
            str_contains($n, 'hvs') || str_contains($n, 'kertas') || str_contains($n, 'majalah') => 'article_outlined',
            str_contains($n, 'telur')                    => 'grid_on_outlined',
            str_contains($n, 'minyak') || str_contains($n, 'jelantah') => 'oil_barrel_outlined',
            str_contains($n, 'aki')                      => 'battery_alert_outlined',
            str_contains($n, 'berbahaya') || str_contains($n, 'b3') => 'warning_amber_rounded',
            str_contains($n, 'plastik')                  => 'shopping_bag_outlined',
            str_contains($n, 'logam')                    => 'hardware_outlined',
            default                                      => 'compost',
        };
    }
}
