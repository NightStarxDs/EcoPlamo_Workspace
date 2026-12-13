<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('setoran', function (Blueprint $table) {
            $table->unsignedBigInteger('id_pengurus')->nullable()->change();
            $table->enum('status', ['menunggu', 'disetujui', 'ditolak'])
                ->default('disetujui')
                ->after('total_nilai_rp');
            $table->text('catatan')->nullable()->after('status');
            $table->timestamp('tanggal_validasi')->nullable()->after('catatan');
        });
    }

    public function down(): void
    {
        Schema::table('setoran', function (Blueprint $table) {
            $table->dropColumn(['status', 'catatan', 'tanggal_validasi']);
        });
    }
};
