<?php

namespace Tests\Feature;

use App\Models\KategoriSampah;
use App\Models\MutasiSaldo;
use App\Models\Pencairan;
use App\Models\PengaturanPencairan;
use App\Models\Pengurus;
use App\Models\Setoran;
use App\Models\User;
use App\Models\Warga;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class MoneyFlowTest extends TestCase
{
    use RefreshDatabase;

    private function makeWarga(float $saldo = 0): Warga
    {
        $user = User::factory()->create([
            'nama_lengkap' => 'Warga Uji',
            'no_whatsapp' => '081' . fake()->unique()->numerify('########'),
            'role' => 'warga',
        ]);

        return Warga::create([
            'id_pengguna' => $user->id_pengguna,
            'tipe_hunian' => 'rumah',
            'alamat' => 'Jl. Uji No. 1',
            'total_saldo' => $saldo,
            'status_verifikasi' => 'terverifikasi',
        ]);
    }

    private function makePengurus(): User
    {
        $user = User::factory()->create([
            'nama_lengkap' => 'Pengurus Uji',
            'role' => 'pengurus',
        ]);
        Pengurus::create([
            'id_pengguna' => $user->id_pengguna,
            'jabatan' => 'Ketua RT',
        ]);
        return $user;
    }

    public function test_warga_token_cannot_access_pengurus_endpoints(): void
    {
        $warga = $this->makeWarga();

        $response = $this->actingAs($warga->user, 'sanctum')
            ->getJson('/api/pengurus/warga-list');

        $response->assertStatus(403);
    }

    public function test_warga_token_cannot_access_dlh_dashboard(): void
    {
        $warga = $this->makeWarga();

        $response = $this->actingAs($warga->user, 'sanctum')
            ->getJson('/api/dlh/dashboard');

        $response->assertStatus(403);
    }

    public function test_approving_setoran_credits_saldo_and_writes_mutasi(): void
    {
        $warga = $this->makeWarga();
        $pengurus = $this->makePengurus();

        $setoran = Setoran::create([
            'id_warga' => $warga->id_pengguna,
            'id_pengurus' => $pengurus->id_pengguna,
            'tanggal' => now()->toDateString(),
            'total_berat_kg' => 5,
            'total_nilai_rp' => 25000,
            'status' => 'menunggu',
        ]);

        $response = $this->actingAs($pengurus, 'sanctum')
            ->postJson("/api/pengurus/setoran/{$setoran->id_setoran}/validasi", [
                'aksi' => 'setujui',
            ]);

        $response->assertStatus(200)->assertJson(['success' => true]);
        $this->assertEquals(25000.0, (float) $warga->fresh()->total_saldo);
        $this->assertDatabaseHas('mutasi_saldo', [
            'id_warga' => $warga->id_pengguna,
            'id_setoran' => $setoran->id_setoran,
            'tipe' => 'kredit',
            'nominal' => 25000,
            'saldo_setelah_mutasi' => 25000,
        ]);
    }

    public function test_catat_setoran_uses_harga_per_kg_and_writes_mutasi(): void
    {
        $warga = $this->makeWarga();
        $pengurus = $this->makePengurus();

        $kategori = KategoriSampah::create([
            'id_pengurus' => $pengurus->id_pengguna,
            'kode' => 'BOTOL',
            'nama_kategori' => 'Botol PET',
            'harga_per_kg' => 5000,
            'satuan' => 'Kg',
            'jenis' => 'Plastik',
            'status' => 'aktif',
        ]);

        $response = $this->actingAs($pengurus, 'sanctum')
            ->postJson('/api/pengurus/setoran', [
                'id_warga' => $warga->id_pengguna,
                'items' => [
                    ['id_kategori' => $kategori->id_kategori, 'berat_kg' => 2],
                ],
            ]);

        $response->assertStatus(201)->assertJson(['success' => true]);

        $setoran = Setoran::where('id_warga', $warga->id_pengguna)->first();
        $this->assertNotNull($setoran);
        $this->assertEquals('disetujui', $setoran->status);
        $this->assertNotNull($setoran->tanggal_validasi);
        $this->assertEquals(10000.0, (float) $setoran->total_nilai_rp);
        $this->assertEquals(10000.0, (float) $warga->fresh()->total_saldo);
        $this->assertDatabaseHas('detail_setoran', [
            'id_setoran' => $setoran->id_setoran,
            'harga_saat_setor' => 5000,
            'subtotal_rp' => 10000,
        ]);
        $this->assertDatabaseHas('mutasi_saldo', [
            'id_warga' => $warga->id_pengguna,
            'id_setoran' => $setoran->id_setoran,
            'tipe' => 'kredit',
            'saldo_setelah_mutasi' => 10000,
        ]);
    }

    public function test_approving_pencairan_debits_saldo_once(): void
    {
        $warga = $this->makeWarga(saldo: 50000);
        $pengurus = $this->makePengurus();

        $aturan = PengaturanPencairan::create([
            'id_pengurus' => $pengurus->id_pengguna,
            'target_minimal' => 50000,
            'tanggal_mulai' => now()->subDay()->toDateString(),
            'tanggal_selesai' => now()->addDay()->toDateString(),
        ]);

        $pencairan = Pencairan::create([
            'id_warga' => $warga->id_pengguna,
            'id_pengaturan' => $aturan->id_pengaturan,
            'nominal_pencairan' => 20000,
            'status' => 'menunggu',
            'tanggal_pengajuan' => now(),
        ]);

        $response = $this->actingAs($pengurus, 'sanctum')
            ->postJson("/api/pengurus/pencairan/{$pencairan->id_pencairan}/validasi", [
                'aksi' => 'setujui',
            ]);

        $response->assertStatus(200)->assertJson(['success' => true]);
        $this->assertEquals(30000.0, (float) $warga->fresh()->total_saldo);
        $this->assertDatabaseHas('mutasi_saldo', [
            'id_warga' => $warga->id_pengguna,
            'id_pencairan' => $pencairan->id_pencairan,
            'tipe' => 'debit',
            'saldo_setelah_mutasi' => 30000,
        ]);

        // Validasi ulang harus ditolak — tidak boleh debit dua kali.
        $again = $this->actingAs($pengurus, 'sanctum')
            ->postJson("/api/pengurus/pencairan/{$pencairan->id_pencairan}/validasi", [
                'aksi' => 'setujui',
            ]);

        $again->assertStatus(422);
        $this->assertEquals(30000.0, (float) $warga->fresh()->total_saldo);
        $this->assertEquals(1, MutasiSaldo::where('id_pencairan', $pencairan->id_pencairan)->count());
    }

    private function makeAturan(int $idPengguna, array $overrides = []): PengaturanPencairan
    {
        return PengaturanPencairan::create(array_merge([
            'id_pengurus' => $idPengguna,
            'target_minimal' => 50000,
            'tanggal_mulai' => now()->subDay()->toDateString(),
            'tanggal_selesai' => now()->addDay()->toDateString(),
        ], $overrides));
    }

    public function test_ajukan_pencairan_creates_pending_request(): void
    {
        $warga = $this->makeWarga(saldo: 100000);
        $pengurus = $this->makePengurus();
        $this->makeAturan($pengurus->id_pengguna);

        $response = $this->actingAs($warga->user, 'sanctum')
            ->postJson('/api/warga/pencairan', ['nominal' => 60000]);

        $response->assertStatus(201)->assertJson(['success' => true]);
        $this->assertDatabaseHas('pencairan', [
            'id_warga' => $warga->id_pengguna,
            'nominal_pencairan' => 60000,
            'status' => 'menunggu',
        ]);
    }

    public function test_ajukan_pencairan_rejects_second_pending_request(): void
    {
        $warga = $this->makeWarga(saldo: 100000);
        $pengurus = $this->makePengurus();
        $this->makeAturan($pengurus->id_pengguna);

        $this->actingAs($warga->user, 'sanctum')
            ->postJson('/api/warga/pencairan', ['nominal' => 60000])
            ->assertStatus(201);

        $this->actingAs($warga->user, 'sanctum')
            ->postJson('/api/warga/pencairan', ['nominal' => 30000])
            ->assertStatus(422);

        $this->assertEquals(1, Pencairan::where('id_warga', $warga->id_pengguna)->count());
    }

    public function test_ajukan_pencairan_rejects_outside_schedule_window(): void
    {
        $warga = $this->makeWarga(saldo: 100000);
        $pengurus = $this->makePengurus();
        $this->makeAturan($pengurus->id_pengguna, [
            'tanggal_mulai' => now()->subDays(10)->toDateString(),
            'tanggal_selesai' => now()->subDays(5)->toDateString(),
        ]);

        $this->actingAs($warga->user, 'sanctum')
            ->postJson('/api/warga/pencairan', ['nominal' => 60000])
            ->assertStatus(422);

        $this->assertEquals(0, Pencairan::where('id_warga', $warga->id_pengguna)->count());
    }

    public function test_export_url_issues_signed_url_that_grants_access(): void
    {
        $pengurus = $this->makePengurus();

        $res = $this->actingAs($pengurus, 'sanctum')
            ->getJson('/api/pengurus/export-url?type=pdf');

        $res->assertStatus(200)->assertJson(['success' => true]);
        $url = $res->json('data.url');
        $this->assertNotNull($url);
        $this->assertStringContainsString('signature=', $url);

        // URL bertanda tangan bisa diakses tanpa Bearer token.
        $path = parse_url($url, PHP_URL_PATH) . '?' . parse_url($url, PHP_URL_QUERY);
        $this->get($path)->assertStatus(200);
    }

    public function test_export_endpoint_rejects_unsigned_request(): void
    {
        $this->get('/api/pengurus/download/pdf')->assertStatus(403);
        $this->get('/api/pengurus/download/pdf?u=1&signature= forged')->assertStatus(403);
    }
}
