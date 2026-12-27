<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Judul pengumuman boleh 200 karakter; notifikasi harus menampungnya
     * karena judul pengumuman disalin apa adanya ke broadcast notifikasi.
     */
    public function up(): void
    {
        Schema::table('notifikasi', function (Blueprint $table) {
            $table->string('judul', 200)->change();
        });
    }

    public function down(): void
    {
        Schema::table('notifikasi', function (Blueprint $table) {
            $table->string('judul', 150)->change();
        });
    }
};
