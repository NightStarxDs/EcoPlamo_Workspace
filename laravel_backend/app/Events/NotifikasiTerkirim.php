<?php

namespace App\Events;

use App\Models\Notifikasi;
use Illuminate\Broadcasting\InteractsWithSockets;
use Illuminate\Broadcasting\PrivateChannel;
use Illuminate\Contracts\Broadcasting\ShouldBroadcastNow;
use Illuminate\Foundation\Events\Dispatchable;
use Illuminate\Queue\SerializesModels;

/**
 * Event Broadcast Real-Time Notifikasi (US-11 · Laravel Echo / Reverb).
 * - Tipe personal  -> PrivateChannel('notifikasi.user.{id_pengguna}')
 * - Tipe broadcast -> PrivateChannel('notifikasi.{role}') per target_role
 */
class NotifikasiTerkirim implements ShouldBroadcastNow
{
    use Dispatchable, InteractsWithSockets, SerializesModels;

    public function __construct(public Notifikasi $notifikasi)
    {
    }

    public function broadcastOn(): array
    {
        if ($this->notifikasi->tipe === 'personal' && $this->notifikasi->id_pengguna) {
            return [
                new PrivateChannel('notifikasi.user.' . $this->notifikasi->id_pengguna),
            ];
        }

        // Broadcast ditujukan ke channel privat per-role agar payload
        // (nama + nominal transaksi) tidak bisa didengar publik.
        $role = $this->notifikasi->target_role ?: 'all';
        if ($role === 'all') {
            return array_map(
                fn (string $r) => new PrivateChannel("notifikasi.{$r}"),
                ['warga', 'pengurus', 'dlh']
            );
        }

        return [new PrivateChannel("notifikasi.{$role}")];
    }

    public function broadcastAs(): string
    {
        return 'notifikasi.baru';
    }

    public function broadcastWith(): array
    {
        return [
            'id_notifikasi' => $this->notifikasi->id_notifikasi,
            'tipe' => $this->notifikasi->tipe,
            'target_role' => $this->notifikasi->target_role,
            'kategori' => $this->notifikasi->kategori,
            'judul' => $this->notifikasi->judul,
            'pesan' => $this->notifikasi->pesan,
            'created_at' => optional($this->notifikasi->created_at)->toIso8601String(),
        ];
    }
}
