<?php

use Illuminate\Support\Facades\Broadcast;

Broadcast::channel('notifikasi.user.{id}', function ($user, $id) {
    return (int) $user->id_pengguna === (int) $id;
});

Broadcast::channel('notifikasi.{role}', function ($user, string $role) {
    return in_array($user->role, ['warga', 'pengurus', 'dlh'], true)
        && $user->role === $role;
});
