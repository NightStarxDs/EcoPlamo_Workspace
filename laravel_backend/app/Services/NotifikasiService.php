<?php

namespace App\Services;

use App\Events\NotifikasiTerkirim;
use App\Models\Notifikasi;
use App\Models\User;
use Illuminate\Support\Facades\Log;

class NotifikasiService
{
    public function __construct(
        protected WhatsappGatewayService $whatsapp
    ) {
    }

    /**
     * Kirim notifikasi spesifik ke 1 user (tersimpan di DB + broadcast Laravel Echo + opsional WA personal).
     */
    public function kirimPersonal(
        int $idPengguna,
        string $kategori,
        string $judul,
        string $pesan,
        bool $kirimWhatsapp = false,
        string $pengirim = 'Eco Plamo'
    ): ?Notifikasi {
        $notif = null;
        try {
            $notif = Notifikasi::create([
                'id_pengguna' => $idPengguna,
                'target_role' => null,
                'tipe' => 'personal',
                'kategori' => $kategori,
                'judul' => $judul,
                'pesan' => $pesan,
                'is_read' => false,
            ]);

            $this->dispatchBroadcast($notif);
        } catch (\Throwable $e) {
            Log::warning("NotifikasiService::kirimPersonal DB/Echo gagal: {$e->getMessage()}");
        }

        if ($kirimWhatsapp) {
            try {
                $user = User::find($idPengguna);
                if ($user && !empty($user->no_whatsapp)) {
                    $this->whatsapp->kirimPesanPersonal(
                        $user->no_whatsapp,
                        $this->formatPesanWhatsapp($kategori, $judul, $pesan, $pengirim)
                    );
                }
            } catch (\Throwable $e) {
                Log::warning("NotifikasiService::kirimPersonal WA gagal: {$e->getMessage()}");
            }
        }

        return $notif;
    }

    /**
     * Kirim notifikasi broadcast umum (tersimpan di DB + broadcast Laravel Echo + opsional WA Grup).
     */
    public function kirimBroadcast(
        string $kategori,
        string $judul,
        string $pesan,
        string $targetRole = 'all',
        bool $kirimWhatsappGrup = false,
        string $pengirim = 'Eco Plamo'
    ): ?Notifikasi {
        $notif = null;
        try {
            $notif = Notifikasi::create([
                'id_pengguna' => null,
                'target_role' => $targetRole,
                'tipe' => 'broadcast',
                'kategori' => $kategori,
                'judul' => $judul,
                'pesan' => $pesan,
                'is_read' => false,
            ]);

            $this->dispatchBroadcast($notif);
        } catch (\Throwable $e) {
            Log::warning("NotifikasiService::kirimBroadcast DB/Echo gagal: {$e->getMessage()}");
        }

        if ($kirimWhatsappGrup) {
            try {
                $this->whatsapp->kirimPesanGrup(
                    $this->formatPesanWhatsapp($kategori, $judul, $pesan, $pengirim)
                );
            } catch (\Throwable $e) {
                Log::warning("NotifikasiService::kirimBroadcast WA gagal: {$e->getMessage()}");
            }
        }

        return $notif;
    }

    protected function formatPesanWhatsapp(
        string $kategori,
        string $judul,
        string $pesan,
        string $pengirim = 'Eco Plamo'
    ): string {
        $labelKategori = ucfirst(trim($kategori));
        $labelPengirim = trim($pengirim) !== '' ? trim($pengirim) : 'Eco Plamo';

        return "*[{$labelKategori}] {$judul}*\n\n{$pesan}\n\n— *{$labelPengirim}*";
    }

    protected function dispatchBroadcast(Notifikasi $notif): void
    {
        try {
            event(new NotifikasiTerkirim($notif));
        } catch (\Throwable $e) {
            // Jangan gagalkan transaksi jika server Reverb/Echo lokal belum dijalankan
            Log::info("Broadcast Echo dilewati: {$e->getMessage()}");
        }
    }
}
