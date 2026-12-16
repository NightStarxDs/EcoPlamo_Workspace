<?php

namespace App\Http\Controllers;

use App\Models\User;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\URL;

abstract class Controller
{
    /**
     * Resolve user untuk endpoint export: Bearer token (sanctum)
     * atau signed URL berumur pendek.
     */
    protected function resolveExportUser(Request $request): ?User
    {
        if ($request->user()) {
            return $request->user();
        }

        if (URL::hasValidSignature($request)) {
            $id = $request->query('u');
            return $id ? User::find($id) : null;
        }

        return null;
    }
}
