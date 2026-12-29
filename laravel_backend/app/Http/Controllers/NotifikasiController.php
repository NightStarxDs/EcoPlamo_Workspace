<?php

namespace App\Http\Controllers;

use App\Models\Notifikasi;
use Carbon\Carbon;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class NotifikasiController extends Controller
{
    /**
     * Daftar notifikasi user (personal + broadcast sesuai role) beserta unread_count.
     * GET /api/notifikasi
     */
    public function index(Request $request)
    {
        $user = $request->user();
        $rows = $this->visibleQuery($user->id_pengguna, $user->role)
            ->orderByDesc('created_at')
            ->limit(50)
            ->get();

        $broadcastReadIds = DB::table('notifikasi_baca')
            ->where('id_pengguna', $user->id_pengguna)
            ->pluck('id_notifikasi')
            ->flip();

        $items = $rows->map(function (Notifikasi $n) use ($broadcastReadIds) {
            $isRead = $n->tipe === 'personal'
                ? (bool) $n->is_read
                : $broadcastReadIds->has($n->id_notifikasi);

            return [
                'id_notifikasi' => $n->id_notifikasi,
                'tipe' => $n->tipe,
                'kategori' => $n->kategori,
                'judul' => $n->judul,
                'pesan' => $n->pesan,
                'is_read' => $isRead,
                'tanggal' => Carbon::parse($n->created_at)->translatedFormat('d M Y, H:i'),
                'created_at' => $n->created_at,
            ];
        });

        // Hitung unread dari seluruh notifikasi (bukan hanya 50 item terambil)
        // agar konsisten dengan GET /notifikasi/unread-count.
        $unreadCount = $this->countUnread($user->id_pengguna, $user->role);

        return response()->json([
            'success' => true,
            'unread_count' => $unreadCount,
            'data' => $items->values(),
        ]);
    }

    /**
     * Ringkas jumlah notifikasi belum dibaca untuk indikator lonceng AppBar.
     * GET /api/notifikasi/unread-count
     */
    public function unreadCount(Request $request)
    {
        $user = $request->user();

        return response()->json([
            'success' => true,
            'unread_count' => $this->countUnread($user->id_pengguna, $user->role),
        ]);
    }

    /**
     * Tandai satu notifikasi sudah dibaca.
     * POST /api/notifikasi/{id}/baca
     */
    public function tandaiDibaca(Request $request, int $id)
    {
        $user = $request->user();
        $notif = $this->visibleQuery($user->id_pengguna, $user->role)
            ->where('id_notifikasi', $id)
            ->first();

        if (!$notif) {
            return response()->json([
                'success' => false,
                'message' => 'Notifikasi tidak ditemukan.',
            ], 404);
        }

        if ($notif->tipe === 'personal') {
            if (!$notif->is_read) {
                $notif->update([
                    'is_read' => true,
                    'read_at' => now(),
                ]);
            }
        } else {
            DB::table('notifikasi_baca')->updateOrInsert(
                [
                    'id_notifikasi' => $notif->id_notifikasi,
                    'id_pengguna' => $user->id_pengguna,
                ],
                ['read_at' => now()]
            );
        }

        return response()->json([
            'success' => true,
            'unread_count' => $this->countUnread($user->id_pengguna, $user->role),
        ]);
    }

    /**
     * Tandai seluruh notifikasi milik user sebagai sudah dibaca.
     * POST /api/notifikasi/baca-semua
     */
    public function tandaiSemuaDibaca(Request $request)
    {
        $user = $request->user();
        $now = now();

        Notifikasi::where('tipe', 'personal')
            ->where('id_pengguna', $user->id_pengguna)
            ->where('is_read', false)
            ->update([
                'is_read' => true,
                'read_at' => $now,
            ]);

        $broadcastIds = Notifikasi::where('tipe', 'broadcast')
            ->where(function ($q) use ($user) {
                $q->whereNull('target_role')
                    ->orWhere('target_role', 'all')
                    ->orWhere('target_role', $user->role);
            })
            ->whereNotIn('id_notifikasi', function ($sub) use ($user) {
                $sub->select('id_notifikasi')
                    ->from('notifikasi_baca')
                    ->where('id_pengguna', $user->id_pengguna);
            })
            ->pluck('id_notifikasi');

        $rows = $broadcastIds->map(fn ($bid) => [
            'id_notifikasi' => $bid,
            'id_pengguna' => $user->id_pengguna,
            'read_at' => $now,
        ])->all();

        foreach (array_chunk($rows, 500) as $chunk) {
            DB::table('notifikasi_baca')->insertOrIgnore($chunk);
        }

        return response()->json([
            'success' => true,
            'unread_count' => 0,
            'message' => 'Semua notifikasi ditandai sudah dibaca.',
        ]);
    }

    protected function visibleQuery(int $idPengguna, string $role)
    {
        return Notifikasi::where(function ($q) use ($idPengguna, $role) {
            $q->where(function ($p) use ($idPengguna) {
                $p->where('tipe', 'personal')
                    ->where('id_pengguna', $idPengguna);
            })->orWhere(function ($b) use ($role) {
                $b->where('tipe', 'broadcast')
                    ->where(function ($r) use ($role) {
                        $r->whereNull('target_role')
                            ->orWhere('target_role', 'all')
                            ->orWhere('target_role', $role);
                    });
            });
        });
    }

    protected function countUnread(int $idPengguna, string $role): int
    {
        $personalUnread = Notifikasi::where('tipe', 'personal')
            ->where('id_pengguna', $idPengguna)
            ->where('is_read', false)
            ->count();

        $broadcastUnread = Notifikasi::where('tipe', 'broadcast')
            ->where(function ($r) use ($role) {
                $r->whereNull('target_role')
                    ->orWhere('target_role', 'all')
                    ->orWhere('target_role', $role);
            })
            ->whereNotIn('id_notifikasi', function ($sub) use ($idPengguna) {
                $sub->select('id_notifikasi')
                    ->from('notifikasi_baca')
                    ->where('id_pengguna', $idPengguna);
            })
            ->count();

        return $personalUnread + $broadcastUnread;
    }
}
