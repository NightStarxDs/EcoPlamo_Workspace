<?php

namespace App\Services;

use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Log;

/**
 * Template Service Integrasi WhatsApp Gateway (US-11).
 *
 * Siap dihubungkan ke Fonnte, Wablas, atau WAHA melalui .env (config/whatsapp.php).
 * Selama WHATSAPP_GATEWAY_ENABLED=false atau token belum diisi, pengiriman
 * dicatat ke log Laravel agar alur transaksi utama tetap berjalan normal.
 */
class WhatsappGatewayService
{
    public function isConfigured(): bool
    {
        return config('whatsapp.enabled') === true
            && !empty(config('whatsapp.url'))
            && !empty(config('whatsapp.token'));
    }

    /**
     * Kirim pesan personal ke nomor WhatsApp warga/pengguna.
     */
    public function kirimPesanPersonal(string $noWhatsapp, string $pesan): array
    {
        $target = $this->formatNomor($noWhatsapp);
        if ($target === '') {
            return [
                'success' => false,
                'skipped' => true,
                'message' => 'Nomor WhatsApp tujuan kosong.',
            ];
        }

        return $this->kirim($target, $pesan, 'personal');
    }

    /**
     * Kirim pesan broadcast ke Grup WhatsApp posko/warga.
     */
    public function kirimPesanGrup(string $pesan, ?string $groupId = null): array
    {
        $target = trim((string) ($groupId ?? config('whatsapp.group_id')));
        if ($target === '') {
            Log::info('[WhatsApp Template - Grup] WHATSAPP_GROUP_ID belum diisi.', [
                'pesan' => $pesan,
            ]);
            return [
                'success' => false,
                'skipped' => true,
                'message' => 'ID Grup WhatsApp belum dikonfigurasi.',
            ];
        }

        return $this->kirim($target, $pesan, 'grup');
    }

    protected function kirim(string $target, string $pesan, string $channel): array
    {
        if (!$this->isConfigured()) {
            Log::info("[WhatsApp Template - {$channel}] Simulasi kirim (gateway nonaktif)", [
                'target' => $target,
                'pesan' => $pesan,
            ]);
            return [
                'success' => false,
                'skipped' => true,
                'message' => 'WhatsApp Gateway belum diaktifkan di .env.',
            ];
        }

        try {
            $provider = strtolower((string) config('whatsapp.provider', 'fonnte'));
            $url = (string) config('whatsapp.url');
            $token = (string) config('whatsapp.token');
            $timeout = (int) config('whatsapp.timeout_seconds', 8);

            // Payload default kompatibel dengan Fonnte / dapat disesuaikan di sini
            $payload = match ($provider) {
                'waha' => [
                    'chatId' => str_contains($target, '@') ? $target : "{$target}@c.us",
                    'text' => $pesan,
                    'session' => 'default',
                ],
                'wablas' => [
                    'phone' => $target,
                    'message' => $pesan,
                ],
                default => [
                    'target' => $target,
                    'message' => $pesan,
                ],
            };

            $response = Http::timeout($timeout)
                ->withHeaders([
                    'Authorization' => $token,
                    'Accept' => 'application/json',
                ])
                ->post($url, $payload);

            return [
                'success' => $response->successful(),
                'status' => $response->status(),
                'body' => $response->json() ?? $response->body(),
            ];
        } catch (\Throwable $e) {
            Log::warning("[WhatsApp Gateway] Gagal mengirim ({$channel}): {$e->getMessage()}");
            return [
                'success' => false,
                'message' => $e->getMessage(),
            ];
        }
    }

    protected function formatNomor(string $noWhatsapp): string
    {
        $digits = preg_replace('/[^0-9]/', '', $noWhatsapp) ?? '';
        if ($digits === '') {
            return '';
        }
        if (str_starts_with($digits, '0')) {
            return '62' . substr($digits, 1);
        }
        return $digits;
    }
}
