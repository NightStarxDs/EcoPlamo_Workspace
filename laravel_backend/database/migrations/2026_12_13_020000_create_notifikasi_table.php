<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (!Schema::hasTable('notifikasi')) {
            Schema::create('notifikasi', function (Blueprint $table) {
                $table->id('id_notifikasi');
                $table->unsignedBigInteger('id_pengguna')->nullable()->index();
                $table->string('target_role', 20)->nullable()->index();
                $table->enum('tipe', ['personal', 'broadcast'])->default('personal');
                $table->string('kategori', 40)->default('pengumuman');
                $table->string('judul', 150);
                $table->text('pesan');
                $table->boolean('is_read')->default(false);
                $table->timestamp('read_at')->nullable();
                $table->timestamps();

                $table->foreign('id_pengguna')
                    ->references('id_pengguna')
                    ->on('users')
                    ->cascadeOnDelete();
            });
        }

        if (!Schema::hasTable('notifikasi_baca')) {
            Schema::create('notifikasi_baca', function (Blueprint $table) {
                $table->id();
                $table->unsignedBigInteger('id_notifikasi');
                $table->unsignedBigInteger('id_pengguna');
                $table->timestamp('read_at')->useCurrent();

                $table->unique(['id_notifikasi', 'id_pengguna']);
                $table->foreign('id_notifikasi')
                    ->references('id_notifikasi')
                    ->on('notifikasi')
                    ->cascadeOnDelete();
                $table->foreign('id_pengguna')
                    ->references('id_pengguna')
                    ->on('users')
                    ->cascadeOnDelete();
            });
        }
    }

    public function down(): void
    {
        Schema::dropIfExists('notifikasi_baca');
        Schema::dropIfExists('notifikasi');
    }
};
