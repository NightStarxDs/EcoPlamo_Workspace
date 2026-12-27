<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    /**
     * Backfill tanggal_kirim untuk baris lama.
     *
     * - status 'menunggu': belum pernah diverifikasi, jadi updated_at adalah
     *   waktu kirim/revisi TERAKHIR — nilai yang tepat.
     * - status 'ditolak'/'diverifikasi': updated_at sudah tercemar waktu aksi
     *   DLH; created_at (kirim pertama) dipakai sebagai fallback konservatif
     *   karena waktu kirim terakhir tidak dapat dipulihkan.
     */
    public function up(): void
    {
        DB::table('verifikasi_laporan')
            ->whereNull('tanggal_kirim')
            ->where('status', 'menunggu')
            ->update(['tanggal_kirim' => DB::raw('updated_at')]);
    }

    public function down(): void
    {
        // Backfill tidak dapat dibatalkan secara selektif.
    }
};
