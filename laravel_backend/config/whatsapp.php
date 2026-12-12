<?php

/**
 * Template Konfigurasi WhatsApp Gateway (US-11).
 * Isi nilai berikut di file .env Anda saat siap menghubungkan ke provider
 * (contoh: Fonnte, Wablas, atau self-hosted WAHA/Baileys):
 *
 *   WHATSAPP_GATEWAY_ENABLED=true
 *   WHATSAPP_GATEWAY_PROVIDER=fonnte
 *   WHATSAPP_GATEWAY_URL=https://api.fonnte.com/send
 *   WHATSAPP_GATEWAY_TOKEN=isi_token_api_anda
 *   WHATSAPP_GROUP_ID=120363xxxxxxxx@g.us
 */
return [
    'enabled' => (bool) env('WHATSAPP_GATEWAY_ENABLED', false),
    'provider' => env('WHATSAPP_GATEWAY_PROVIDER', 'fonnte'),
    'url' => env('WHATSAPP_GATEWAY_URL', ''),
    'token' => env('WHATSAPP_GATEWAY_TOKEN', ''),
    'group_id' => env('WHATSAPP_GROUP_ID', ''),
    'timeout_seconds' => (int) env('WHATSAPP_GATEWAY_TIMEOUT', 8),
];
