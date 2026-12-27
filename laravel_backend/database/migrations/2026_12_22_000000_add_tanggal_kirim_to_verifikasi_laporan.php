<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Batas snapshot laporan: diisi SETIAP pengurus mengirim/mengirim ulang
     * laporan. Berbeda dengan updated_at yang ikut berubah saat DLH
     * memverifikasi, sehingga agregat DLH tidak lagi ikut memuat setoran
     * yang disetujui setelah laporan dikirim.
     */
    public function up(): void
    {
        Schema::table('verifikasi_laporan', function (Blueprint $table) {
            $table->dateTime('tanggal_kirim')->nullable()->after('tanggal_verifikasi');
        });
    }

    public function down(): void
    {
        Schema::table('verifikasi_laporan', function (Blueprint $table) {
            $table->dropColumn('tanggal_kirim');
        });
    }
};
