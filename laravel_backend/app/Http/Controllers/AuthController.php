<?php

namespace App\Http\Controllers;

use App\Models\User;
use App\Models\Warga;     
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;       
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Validator;

class AuthController extends Controller
{
    /**
     * Registrasi akun warga dari aplikasi Flutter (FR-01).
     * POST /api/register
     */
    public function register(Request $request)
    {
        // Warga yang ditolak pengurus boleh mendaftar ulang dengan nomor
        // WhatsApp yang sama — akunnya di-reset ke status 'menunggu'.
        $noWhatsappNorm = preg_replace('/[^0-9]/', '', (string) $request->no_whatsapp);
        $existingUser = User::with('warga')->where('no_whatsapp', $request->no_whatsapp)
            ->when($noWhatsappNorm !== (string) $request->no_whatsapp, fn ($q) => $q->orWhere('no_whatsapp', $noWhatsappNorm))
            ->first();
        $bisaDaftarUlang = $existingUser
            && $existingUser->role === 'warga'
            && $existingUser->warga
            && $existingUser->warga->status_verifikasi === 'ditolak';

        if ($existingUser && !$bisaDaftarUlang) {
            return response()->json([
                'success' => false,
                'message' => 'Nomor WhatsApp sudah digunakan.',
                'errors'  => ['no_whatsapp' => ['Nomor WhatsApp sudah digunakan.']],
            ], 422);
        }

        $uniqueRule = $bisaDaftarUlang
            ? \Illuminate\Validation\Rule::unique('users', 'no_whatsapp')->ignore($existingUser->id_pengguna)
            : 'unique:users,no_whatsapp';

        $validator = Validator::make($request->all(), [
            'nama_lengkap' => 'required|string|max:100',
            'no_whatsapp' => ['required', 'regex:/^08[0-9]{8,11}$/', $uniqueRule],
            'tipe_hunian' => 'required|in:rumah,ruko,kos,kontrakan',
            'alamat' => 'required|string|max:255',
            'nama_bangunan' => 'nullable|string|max:120',
            'nomor_unit' => 'required_if:tipe_hunian,kos,kontrakan|nullable|string|max:80',
            'nomor_hunian' => 'nullable|string|max:100',
            'password' => 'required|string|min:8',
        ], [
            'nama_lengkap.required' => 'Nama lengkap wajib diisi.',
            'no_whatsapp.required' => 'Nomor WhatsApp wajib diisi.',
            'no_whatsapp.regex' => 'Nomor WhatsApp harus diawali 08 dan berisi 10-13 digit.',
            'no_whatsapp.unique' => 'Nomor WhatsApp sudah digunakan.',
            'tipe_hunian.required' => 'Tipe tempat tinggal wajib dipilih.',
            'tipe_hunian.in' => 'Tipe tempat tinggal harus rumah, ruko, kos, atau kontrakan.',
            'alamat.required' => 'Alamat rumah atau lokasi bangunan wajib diisi.',
            'nomor_unit.required_if' => 'Nomor pintu, kamar, atau lantai wajib diisi untuk kos/kontrakan.',
            'password.required' => 'Kata sandi wajib diisi.',
            'password.min' => 'Kata sandi minimal 8 karakter.',
        ]);

        if ($validator->fails()) {
            return response()->json([
                'success' => false,
                'message' => $validator->errors()->first(),
                'errors'  => $validator->errors(),
            ], 422);
        }

        // Simpan ke tabel users dan warga sekaligus.
        // Jika salah satu gagal, keduanya dibatalkan.
        // Warga 'ditolak' yang mendaftar ulang: akun yang sama di-reset,
        // token lamanya dicabut, dan tiket registrasi baru diterbitkan.
        $user = DB::transaction(function () use ($request, $bisaDaftarUlang, $existingUser) {
            $namaBangunan = $request->tipe_hunian === 'rumah'
                ? null
                : ($request->filled('nama_bangunan') ? trim((string) $request->nama_bangunan) : null);
            $nomorUnit = $request->tipe_hunian === 'rumah'
                ? null
                : ($request->filled('nomor_unit') ? trim((string) $request->nomor_unit) : null);
            $nomorHunian = $request->filled('nomor_hunian')
                ? trim((string) $request->nomor_hunian)
                : $nomorUnit;

            if ($bisaDaftarUlang) {
                $user = $existingUser;
                $user->nama_lengkap = $request->nama_lengkap;
                $user->password = $request->password;
                $user->save();
                $user->tokens()->delete();

                $warga = $user->warga;
                $nomorTiket = 'REG-' . date('Ymd') . '-' . str_pad($user->id_pengguna, 4, '0', STR_PAD_LEFT);
                $warga->fill([
                    'tipe_hunian' => $request->tipe_hunian,
                    'alamat' => $request->alamat,
                    'nama_bangunan' => $namaBangunan,
                    'nomor_unit' => $nomorUnit,
                    'nomor_hunian' => $nomorHunian,
                    'status_verifikasi' => 'menunggu',
                    'nomor_tiket' => $nomorTiket,
                    'uang_pendaftaran' => 10000.00,
                    'status_pembayaran' => 'belum_lunas',
                    'catatan_verifikasi' => null,
                    'verified_at' => null,
                    'verified_by' => null,
                ])->save();

                return $user;
            }

            $user = User::create([
                'nama_lengkap' => $request->nama_lengkap,
                'no_whatsapp' => $request->no_whatsapp,
                'password' => $request->password, // otomatis di-hash (casts di model User)
                'role' => 'warga', // registrasi mandiri selalu sebagai warga
            ]);

            $nomorTiket = 'REG-' . date('Ymd') . '-' . str_pad($user->id_pengguna, 4, '0', STR_PAD_LEFT);

            Warga::create([
                'id_pengguna' => $user->id_pengguna,
                'tipe_hunian' => $request->tipe_hunian,
                'alamat' => $request->alamat,
                'nama_bangunan' => $namaBangunan,
                'nomor_unit' => $nomorUnit,
                'nomor_hunian' => $nomorHunian,
                'total_saldo' => 0,
                'status_verifikasi' => 'menunggu',
                'nomor_tiket' => $nomorTiket,
                'uang_pendaftaran' => 10000.00,
                'status_pembayaran' => 'belum_lunas',
            ]);

            return $user;
        });

        $warga = $user->warga;
        $nomorTiket = $warga->nomor_tiket ?? ('REG-' . date('Ymd') . '-' . str_pad($user->id_pengguna, 4, '0', STR_PAD_LEFT));

        // Auto-login: warga langsung mendapat token agar bisa masuk dan
        // melihat QR registrasi + status menunggu tanpa bingung login manual.
        $token = $user->createToken('eco_plamo_token')->plainTextToken;

        return response()->json([
            'success' => true,
            'message' => 'Pendaftaran berhasil! Akun Anda dibuat — silakan tunjukkan QR registrasi kepada pengurus di posko untuk verifikasi.',
            'nomor_tiket' => $nomorTiket,
            'data' => [
                'token' => $token,
                'id_pengguna' => $user->id_pengguna,
                'nama_lengkap' => $user->nama_lengkap,
                'no_whatsapp' => $user->no_whatsapp,
                'role' => $user->role,
                'nomor_tiket' => $nomorTiket,
                'status_verifikasi' => 'menunggu',
                'biaya_pendaftaran' => 10000,
                'user' => [
                    'id_pengguna'  => $user->id_pengguna,
                    'nama_lengkap' => $user->nama_lengkap,
                    'no_whatsapp'  => $user->no_whatsapp,
                    'role'         => $user->role,
                    'peran'        => $user->role,
                    'role_data'    => $user->getRoleData(),
                ],
            ],
        ], 201);
    }
    /**
     * Handle login request from Flutter app.
     */
    public function login(Request $request)
    {
        $validator = Validator::make($request->all(), [
            'no_whatsapp' => 'required|string',
            'password'    => 'required|string',
        ], [
            'no_whatsapp.required' => 'Nomor WhatsApp wajib diisi.',
            'password.required'    => 'Kata sandi wajib diisi.',
        ]);

        if ($validator->fails()) {
            return response()->json([
                'success' => false,
                'message' => $validator->errors()->first(),
                'errors'  => $validator->errors(),
            ], 422);
        }

        // Normalisasi nomor WhatsApp: hilangkan spasi atau strip jika ada
        $noWhatsapp = preg_replace('/[^0-9]/', '', $request->no_whatsapp);
        $user = User::with(['warga', 'pengurus', 'dlh'])
            ->where('no_whatsapp', $request->no_whatsapp)
            ->orWhere('no_whatsapp', $noWhatsapp)
            ->first();

        // Selalu jalankan Hash::check (termasuk saat user tidak ada) agar
        // waktu respons tidak membocorkan apakah nomor WhatsApp terdaftar.
        $hashToCheck = $user ? $user->password : '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi';

        if (!$user || !Hash::check($request->password, $hashToCheck)) {
            return response()->json([
                'success' => false,
                'message' => 'Nomor WhatsApp atau kata sandi tidak sesuai.',
            ], 401);
        }

        // Warga dengan status 'menunggu' tetap boleh login agar bisa melihat
        // status pendaftaran & QR registrasinya — fitur dibatasi di WargaController.
        // Hanya 'ditolak' yang diblokir dari login.
        if ($user->role === 'warga' && $user->warga) {
            if ($user->warga->status_verifikasi === 'ditolak') {
                return response()->json([
                    'success' => false,
                    'is_rejected' => true,
                    'message' => 'Pendaftaran akun Anda ditolak oleh Pengurus RT/RW: ' . ($user->warga->catatan_verifikasi ?? 'Data domisili tidak sesuai.'),
                ], 403);
            }
        }

        // Buat Sanctum token
        $token = $user->createToken('eco_plamo_token')->plainTextToken;

        return response()->json([
            'success' => true,
            'message' => 'Login berhasil! Selamat datang kembali, ' . $user->nama_lengkap,
            'data'    => [
                'token' => $token,
                'user'  => [
                    'id_pengguna'  => $user->id_pengguna,
                    'nama_lengkap' => $user->nama_lengkap,
                    'no_whatsapp'  => $user->no_whatsapp,
                    'role'         => $user->role,
                    'peran'        => $user->role,
                    'role_data'    => $user->getRoleData(),
                ],
            ],
        ], 200);
    }

    /**
     * Get authenticated user profile.
     */
    public function me(Request $request)
    {
        $user = $request->user()->loadMissing(['warga', 'pengurus', 'dlh']);

        return response()->json([
            'success' => true,
            'data' => [
                'id_pengguna' => $user->id_pengguna,
                'nama_lengkap' => $user->nama_lengkap,
                'no_whatsapp' => $user->no_whatsapp,
                'role' => $user->role,
                'peran' => $user->role,
                'role_data' => $user->getRoleData(),
            ],
        ]);
    }

    /**
     * Handle logout and revoke token.
     */
    public function logout(Request $request)
    {
        $request->user()->currentAccessToken()->delete();

        return response()->json([
            'success' => true,
            'message' => 'Berhasil keluar dari akun.',
        ]);
    }

    /**
     * Update user profile (nama_lengkap, alamat).
     */
    public function updateProfile(Request $request)
    {
        $user = $request->user();

        $validator = Validator::make($request->all(), [
            'nama_lengkap' => 'required|string|max:255',
            'alamat'       => 'nullable|string|max:500',
        ], [
            'nama_lengkap.required' => 'Nama lengkap wajib diisi.',
        ]);

        if ($validator->fails()) {
            return response()->json([
                'success' => false,
                'message' => $validator->errors()->first(),
            ], 422);
        }

        DB::transaction(function () use ($user, $request) {
            $user->nama_lengkap = $request->nama_lengkap;
            $user->save();

            if ($request->has('alamat') && $user->warga) {
                $user->warga->alamat = $request->alamat;
                $user->warga->save();
            }
        });

        // Muat ulang relasi agar role_data (mis. alamat) tidak stale.
        $user->load('warga', 'pengurus', 'dlh');

        return response()->json([
            'success' => true,
            'message' => 'Profil berhasil diperbarui.',
            'data'    => [
                'user' => [
                    'id_pengguna'  => $user->id_pengguna,
                    'nama_lengkap' => $user->nama_lengkap,
                    'no_whatsapp'  => $user->no_whatsapp,
                    'role'         => $user->role,
                    'role_data'    => $user->getRoleData(),
                ],
            ],
        ]);
    }

    /**
     * Change user password.
     */
    public function changePassword(Request $request)
    {
        $user = $request->user();

        $validator = Validator::make($request->all(), [
            'current_password' => 'required|string',
            'new_password'     => 'required|string|min:8|different:current_password',
        ], [
            'current_password.required' => 'Kata sandi saat ini wajib diisi.',
            'new_password.required'     => 'Kata sandi baru wajib diisi.',
            'new_password.min'          => 'Kata sandi baru minimal 8 karakter.',
            'new_password.different'    => 'Kata sandi baru harus berbeda dari kata sandi saat ini.',
        ]);

        if ($validator->fails()) {
            return response()->json([
                'success' => false,
                'message' => $validator->errors()->first(),
            ], 422);
        }

        if (!Hash::check($request->current_password, $user->password)) {
            return response()->json([
                'success' => false,
                'message' => 'Kata sandi saat ini tidak sesuai.',
            ], 400);
        }

        $user->password = $request->new_password;
        $user->save();

        // Cabut semua token lain agar sesi di perangkat lain ikut keluar.
        $user->tokens()->where('id', '!=', $user->currentAccessToken()->id)->delete();

        return response()->json([
            'success' => true,
            'message' => 'Kata sandi berhasil diperbarui.',
        ]);
    }
}
