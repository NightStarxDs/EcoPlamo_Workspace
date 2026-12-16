<?php

namespace App\Http\Middleware;

use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

/**
 * Batasi endpoint ke role tertentu, mis. ->middleware('role:pengurus').
 * Harus dipakai SETELAH auth:sanctum.
 */
class EnsureRole
{
    public function handle(Request $request, Closure $next, string ...$roles): Response
    {
        $user = $request->user();

        if (!$user || !in_array($user->role, $roles, true)) {
            return response()->json([
                'success' => false,
                'message' => 'Akses ditolak. Role tidak memiliki izin untuk endpoint ini.',
            ], 403);
        }

        return $next($request);
    }
}
