<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('verifikasi_laporan', function (Blueprint $table) {
            $table->unique(['bulan', 'tahun']);
        });
    }

    public function down(): void
    {
        Schema::table('verifikasi_laporan', function (Blueprint $table) {
            $table->dropUnique(['bulan', 'tahun']);
        });
    }
};
