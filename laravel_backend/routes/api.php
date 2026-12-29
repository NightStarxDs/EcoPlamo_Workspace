<?php

use App\Http\Controllers\AuthController;
use App\Http\Controllers\WargaController;
use App\Http\Controllers\PengurusController;
use App\Http\Controllers\DlhController;
use App\Http\Controllers\KatalogController;
use App\Http\Controllers\NotifikasiController;
use Illuminate\Broadcasting\BroadcastController;
use Illuminate\Support\Facades\Route;

// Authentication routes (Public)
Route::post('/register', [AuthController::class, 'register'])->middleware('throttle:10,1');
Route::post('/login', [AuthController::class, 'login'])->middleware('throttle:10,1');

// Katalog harga sampah (Public read)
Route::get('/katalog', [KatalogController::class, 'index']);

// Informasi & Pengumuman posko (Public read)
Route::get('/pengumuman', function (\Illuminate\Http\Request $request) {
    $q = trim((string) $request->query('q', ''));

    $query = \App\Models\Pengumuman::orderByDesc('created_at');
    if ($q !== '') {
        $query->where(function ($w) use ($q) {
            $w->where('judul', 'like', "%{$q}%")
              ->orWhere('isi', 'like', "%{$q}%");
        });
    }

    $mapItem = function ($p) {
        return [
            'id' => $p->id_pengumuman,
            'judul' => $p->judul,
            'isi' => $p->isi,
            'kategori' => \App\Models\Pengumuman::tebakKategori($p->kategori, $p->judul),
            'tanggal' => \Carbon\Carbon::parse($p->created_at)->translatedFormat('d M Y'),
            'created_at' => $p->created_at,
        ];
    };

    if ($request->query->has('page')) {
        $perPage = min(50, max(1, (int) $request->query('per_page', 20)));
        $page = max(1, (int) $request->query('page'));
        $paginator = $query->paginate($perPage, ['*'], 'page', $page);

        return response()->json([
            'success' => true,
            'data' => collect($paginator->items())->map($mapItem)->values(),
            'meta' => [
                'page' => $paginator->currentPage(),
                'per_page' => $paginator->perPage(),
                'total' => $paginator->total(),
                'has_more' => $paginator->hasMorePages(),
            ],
        ]);
    }

    $pengumuman = $query->limit(50)->get()->map($mapItem);

    return response()->json([
        'success' => true,
        'data' => $pengumuman,
    ]);
});

// Authenticated routes
Route::middleware('auth:sanctum')->group(function () {
    Route::get('/me', [AuthController::class, 'me']);
    Route::post('/logout', [AuthController::class, 'logout']);
    Route::post('/profile/update', [AuthController::class, 'updateProfile']);
    Route::post('/profile/change-password', [AuthController::class, 'changePassword']);

    // ── Auth endpoint untuk private channel (mobile pakai Bearer token,
    //    bukan session web — route /broadcasting/auth bawaan hanya 'web') ──
    Route::match(['get', 'post'], '/broadcasting/auth', [BroadcastController::class, 'authenticate']);

    // ── Notifikasi Multi-Channel (US-11) ─────────────────────────────────────
    Route::get('/notifikasi', [NotifikasiController::class, 'index']);
    Route::get('/notifikasi/unread-count', [NotifikasiController::class, 'unreadCount']);
    Route::post('/notifikasi/{id}/baca', [NotifikasiController::class, 'tandaiDibaca']);
    Route::post('/notifikasi/baca-semua', [NotifikasiController::class, 'tandaiSemuaDibaca']);

    // ── Pengurus Routes ───────────────────────────────────────────────────────
    Route::prefix('pengurus')->middleware('role:pengurus')->group(function () {
        Route::get('/dashboard', [PengurusController::class, 'dashboard']);
        Route::get('/verifikasi-warga', [PengurusController::class, 'getDaftarVerifikasi']);
        Route::post('/verifikasi-warga/{id}/setujui', [PengurusController::class, 'setujuiWarga']);
        Route::post('/verifikasi-warga/{id}/tolak', [PengurusController::class, 'tolakWarga']);
        Route::get('/warga-list', [PengurusController::class, 'wargaList']);
        Route::get('/setoran', [PengurusController::class, 'setoranList']);
        Route::post('/setoran', [PengurusController::class, 'catatSetoran']);
        Route::post('/setoran/{id}/validasi', [PengurusController::class, 'validasiSetoran']);
        Route::get('/pencairan', [PengurusController::class, 'pencairanList']);
        Route::post('/pencairan/{id}/validasi', [PengurusController::class, 'validasiPencairan']);
        Route::get('/pengaturan-pencairan', [PengurusController::class, 'getPengaturanPencairan']);
        Route::post('/pengaturan-pencairan', [PengurusController::class, 'simpanPengaturanPencairan']);
        Route::get('/laporan', [PengurusController::class, 'laporanRekap']);
        Route::post('/laporan/kirim', [PengurusController::class, 'kirimLaporan']);
        Route::get('/export-url', [PengurusController::class, 'exportUrl']);
        Route::post('/pengumuman', [PengurusController::class, 'buatPengumuman']);
        Route::delete('/pengumuman/{id}', [PengurusController::class, 'hapusPengumuman']);
        Route::post('/katalog', [KatalogController::class, 'store']);
        Route::put('/katalog/{id}', [KatalogController::class, 'update']);
        Route::post('/katalog/{id}/toggle-status', [KatalogController::class, 'toggleStatus']);
        Route::delete('/katalog/{id}', [KatalogController::class, 'destroy']);
    });

    // ── Warga Routes ──────────────────────────────────────────────────────────
    Route::middleware('role:warga')->group(function () {
        Route::get('/warga/dashboard', [WargaController::class, 'dashboard']);
        Route::get('/warga/setoran', [WargaController::class, 'riwayatSetoran']);
        Route::post('/warga/setoran', [WargaController::class, 'ajukanSetoran']);
        Route::post('/warga/pencairan', [WargaController::class, 'ajukanPencairan']);
        Route::get('/warga/mutasi', [WargaController::class, 'mutasiSaldo']);
    });

    // ── DLH Routes ────────────────────────────────────────────────────────────
    Route::prefix('dlh')->middleware('role:dlh')->group(function () {
        Route::get('/dashboard', [DlhController::class, 'dashboard']);
        Route::get('/verifikasi', [DlhController::class, 'verifikasiList']);
        Route::post('/verifikasi', [DlhController::class, 'simpanVerifikasi']);
        Route::get('/export/excel', [DlhController::class, 'exportExcel']);
        Route::get('/export/berita-acara', [DlhController::class, 'exportBeritaAcara']);
        Route::get('/export-url', [DlhController::class, 'exportUrl']);
    });
});

// Export via signed URL berumur pendek (maks 10 menit) — token Sanctum
// tidak lagi dibawa di query string.
Route::get('/dlh/download/excel', [DlhController::class, 'exportExcel'])->name('export.dlh.excel');
Route::get('/dlh/download/berita-acara', [DlhController::class, 'exportBeritaAcara'])->name('export.dlh.berita-acara');
Route::get('/pengurus/download/excel', [PengurusController::class, 'exportLaporanExcel'])->name('export.pengurus.excel');
Route::get('/pengurus/download/pdf', [PengurusController::class, 'exportLaporanPdf'])->name('export.pengurus.pdf');
