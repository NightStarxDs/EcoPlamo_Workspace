<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;

class Pengumuman extends Model
{
    use HasFactory;

    protected $table = 'pengumuman';
    protected $primaryKey = 'id_pengumuman';
    public $timestamps = false;

    protected $fillable = [
        'id_pengurus',
        'judul',
        'kategori',
        'isi',
        'created_at',
    ];

    protected $casts = [
        'created_at' => 'datetime',
    ];

    public function pengurus()
    {
        return $this->belongsTo(Pengurus::class, 'id_pengurus', 'id_pengguna');
    }

    /**
     * Tebak kategori dari judul bila belum diisi eksplisit.
     * Dipakai saat membuat pengumuman dan saat membaca data lama.
     */
    public static function tebakKategori(?string $kategori, string $judul): string
    {
        if (!empty($kategori) && $kategori !== 'Pengumuman') {
            return $kategori;
        }
        $lower = strtolower($judul);
        if (str_contains($lower, 'jadwal') || str_contains($lower, 'agenda') || str_contains($lower, 'kegiatan') || str_contains($lower, 'pencairan')) {
            return 'Agenda';
        }
        if (str_contains($lower, 'tips') || str_contains($lower, 'cara') || str_contains($lower, 'edukasi') || str_contains($lower, 'daur ulang')) {
            return 'Edukasi';
        }
        return 'Pengumuman';
    }
}
