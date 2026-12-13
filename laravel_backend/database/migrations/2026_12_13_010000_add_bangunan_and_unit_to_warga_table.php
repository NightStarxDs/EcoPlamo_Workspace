<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('warga', function (Blueprint $table) {
            if (!Schema::hasColumn('warga', 'nama_bangunan')) {
                $table->string('nama_bangunan', 120)->nullable()->after('alamat');
            }
            if (!Schema::hasColumn('warga', 'nomor_unit')) {
                $table->string('nomor_unit', 80)->nullable()->after('nama_bangunan');
            }
        });
    }

    public function down(): void
    {
        Schema::table('warga', function (Blueprint $table) {
            $cols = array_values(array_filter([
                Schema::hasColumn('warga', 'nama_bangunan') ? 'nama_bangunan' : null,
                Schema::hasColumn('warga', 'nomor_unit') ? 'nomor_unit' : null,
            ]));
            if (!empty($cols)) {
                $table->dropColumn($cols);
            }
        });
    }
};
