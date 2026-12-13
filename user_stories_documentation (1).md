# Dokumentasi Sistem & User Stories - Bank Sampah Unit (BSU)

Dokumen ini menjadi referensi utama (*single source of truth*) mengenai konteks bisnis, aturan operasional, dan daftar *User Story* (`US-01` hingga `US-11`) untuk pengembangan dan pengujian akhir (*End-to-End Testing / UAT*) pada sistem Tabungan Bank Sampah Unit.

---

## 1. Konteks Bisnis, Demografi & Alur Operasional (Hybrid Online–Offline)

Sistem ini melayani masyarakat perumahan dengan target demografi dominan usia **dewasa hingga lansia (*middle to elder*)**, sehingga alur sistem dirancang sederhana, mudah dipahami, dan mengombinasikan pencatatan digital dengan serah terima fisik secara tunai (*cash*):

1. **Registrasi Mandiri & Verifikasi Domisili via Kode Unik QR (Online $\rightarrow$ Offline):**
   * Warga mendaftar secara mandiri di aplikasi dan memilih jenis hunian: **Rumah Biasa** atau **Kontrakan/Kos** (wajib mengisi **Nomor Pintu** untuk menghindari tumpang tindih penghuni dalam satu alamat).
   * Akun baru berstatus **`Belum Terverifikasi`** dan mendapatkan **Kartu QR Code beserta Kode Unik Nasabah**. Warga tetap dapat login dengan akses terbatas untuk menampilkan QR/Kode Unik miliknya.
   * Warga datang ke posko membayar uang registrasi secara tunai dan memvalidasi alamat rumah. Pengurus melakukan verifikasi menggunakan **input Kode Unik QR** (sebagai *fallback* praktis sebelum pemindaian kamera diimplementasikan) untuk mengaktifkan akun warga.
2. **Pengajuan Penyetoran oleh Warga & Validasi Pengurus (Online $\rightarrow$ Offline):**
   * Warga berstatus `Aktif` mengajukan penyetoran melalui aplikasi dengan memilih kategori/jenis sampah yang akan disetor beserta jumlah beratnya (kg). Pengajuan tersimpan dengan status `Menunggu Validasi`.
   * Warga membawa sampah terpilah ke posko. Pengurus mencocokkan fisik sampah dengan daftar pengajuan setoran warga tersebut (atau memindai/mencari Kode Unik QR warga), lalu memilih **Setujui** atau **Tolak**.
   * Jika disetujui, sistem otomatis menghitung konversi rupiah dengan skema **1:1 (tanpa potongan margin)** berdasarkan master harga per kg dan menambahkannya ke saldo digital warga.
3. **Setoran Fisik ke DLH & Pencairan Dana Tunai ke Kas Desa (Hybrid Online–Offline):**
   * Pengurus mengumpulkan sampah warga dalam satu periode, membawa fisik sampah tersebut ke Dinas Lingkungan Hidup (DLH), dan menampilkannya pada rekapitulasi sistem.
   * Petugas DLH mencocokkan berat fisik sampah dengan data agregat di Dasbor DLH, menyerahkan uang tunai (*cash*) secara langsung kepada pengurus, memverifikasi laporan di sistem, dan mencetak **Berita Acara Serah Terima (PDF/Excel)**.
4. **Pengumuman & Pencairan Insentif Warga (Online $\rightarrow$ Offline):**
   * Pengurus membuka jadwal pencairan dan memublikasikan pengumuman di sistem. Warga yang memenuhi target saldo mengajukan klaim di aplikasi, lalu mengambil uang tunai di posko sesuai jadwal.
5. **Strategi Notifikasi Multi-Channel (Internal & Eksternal):**
   * **Tipe Target:** Sistem membedakan dua jenis pengiriman notifikasi, yaitu **Notifikasi Spesifik User (Personal)** untuk aktivitas akun pribadi (verifikasi akun, saldo setoran masuk, persetujuan klaim) dan **Notifikasi Broadcast (Umum)** untuk pengumuman posko atau informasi komunitas.
   * **Notifikasi Internal Aplikasi (Laravel Echo / Broadcasting):** Pengiriman notifikasi *real-time* ke dalam aplikasi melalui kanal privat (*user-specific*) dan kanal publik (*broadcast*), sekaligus tersimpan di daftar riwayat notifikasi (ikon lonceng).
   * **Notifikasi Eksternal (WhatsApp Gateway):** Integrasi ke WhatsApp untuk pengumuman penting dan pemberitahuan transaksi tertentu agar tetap terbaca oleh warga *middle-to-elder* meskipun tidak sedang membuka aplikasi.

---

## 2. Ringkasan Daftar User Stories

| No | Kode US | Story Points | Nama User Story | Role | Status |
| :---: | :---: | :---: | :--- | :--- | :---: |
| 1 | `US-01` | 3 | Registrasi Akun Warga & Generate Kode Unik QR | Warga | Done |
| 2 | `US-02` | 3 | Autentikasi (Login & Logout) & Verifikasi Akun di Posko | Semua Role | Done |
| 3 | `US-03` | 2 | Pengurus Mengelola Master Kategori & Harga Sampah | Pengurus | Done |
| 4 | `US-04` | 5 | Pengajuan Setoran Warga & Validasi Pengurus | Warga & Pengurus | In Progress |
| 5 | `US-05` | 5 | Pengurus Mengelola Aturan, Pengumuman & Broadcast WA | Pengurus | Done |
| 6 | `US-06` | 3 | Warga Melihat Riwayat Setoran dan Saldo | Warga | Done |
| 7 | `US-07` | 5 | Warga Mengajukan Klaim Tunai | Warga | Done |
| 8 | `US-08` | 3 | Pengurus Memvalidasi Klaim Tunai | Pengurus | Done |
| 9 | `US-09` | 5 | Pengurus Melihat Laporan & Ekspor Statistik | Pengurus | In Progress |
| 10 | `US-10` | 5 | DLH Akses Agregat, Verifikasi dan Ekspor | DLH | In Progress |
| 11 | `US-11` | 3 | Notifikasi Aplikasi (Broadcast Umum & Pemberitahuan) | Semua Role | To Do |

---

## 3. Detail Spesifikasi & Acceptance Criteria

### 1. [US-01] [SP: 3] Registrasi Akun Warga & Generate Kode Unik QR
* **Role:** Warga
* **User Story:** Sebagai Warga, saya ingin mendaftar akun mandiri dengan memilih jenis hunian (Rumah Biasa atau Kontrakan/Kos beserta Nomor Pintu) dan mendapatkan QR Code / Kode Unik verifikasi, sehingga saya dapat memvalidasi pembayaran registrasi dan domisili di posko tanpa tertukar dengan warga lain.
* **Acceptance Criteria:**
  1. Form registrasi meminta input data valid: Nama Lengkap, No. WhatsApp aktif, Kata Sandi, Alamat/Blok, serta pilihan **Jenis Hunian** (`Rumah Biasa` atau `Kontrakan/Kos`).
  2. Jika memilih `Kontrakan/Kos`, sistem mewajibkan pengisian field **Nomor Pintu** (untuk membedakan penyewa dalam satu bangunan).
  3. Data tersimpan di database dengan status awal `Belum Terverifikasi` dan menghasilkan **QR Code** beserta **Kode Unik Nasabah** yang dapat disalin/ditampilkan.
  4. Muncul notifikasi sukses dan pengguna diarahkan ke halaman login.

### 2. [US-02] [SP: 3] Autentikasi (Login & Logout) & Verifikasi Akun di Posko
* **Role:** Pengguna (Warga, Pengurus, DLH)
* **User Story:** Sebagai Pengguna, saya ingin masuk (login) ke sistem sesuai hak akses dan keluar (logout) dengan aman, serta bagi pengurus dapat memverifikasi akun warga via Kode Unik QR di posko, sehingga setiap peran mengakses dasbor yang tepat dan hanya warga terverifikasi yang dapat bertransaksi.
* **Acceptance Criteria:**
  1. Form login meminta Nomor WA/Username dan Kata Sandi, lalu memvalidasi kredensial dan hak akses (*role*).
  2. Warga berstatus `Belum Terverifikasi` tetap dapat login dengan **akses terbatas** yang menampilkan Kartu QR Code, Kode Unik Nasabah, dan informasi pembayaran registrasi di posko.
  3. Tersedia fitur **Verifikasi Warga** pada dasbor Pengurus menggunakan **input/tempel Kode Unik QR** (serta kesiapan komponen kamera) untuk menampilkan detail pendaftar (Nama, Jenis Hunian, Alamat, Nomor Pintu) dan mengubah status akun menjadi `Aktif`.
  4. Saat status berubah menjadi `Aktif`, sistem mengirimkan **Push Notification** ke akun warga tersebut.
  5. Tersedia tombol logout untuk menghapus sesi pada semua *role*.

### 3. [US-03] [SP: 2] Pengurus Mengelola Master Kategori & Harga Sampah
* **Role:** Pengurus
* **User Story:** Sebagai Pengurus, saya ingin mengelola master harga jenis sampah, sehingga nilai konversi selalu akurat mengikuti harga pasar dan selaras 1:1 dengan nilai tebus DLH.
* **Acceptance Criteria:**
  1. Tersedia form tambah/ubah kategori dan harga sampah per kg (skema konversi 1:1 antara saldo warga dan nilai tagihan ke DLH).
  2. Perubahan harga tersimpan di database dan hanya berlaku untuk transaksi penyetoran baru (tidak mengubah riwayat transaksi lama).

### 4. [US-04] [SP: 5] Pengajuan Setoran Warga & Validasi Pengurus
* **Role:** Warga & Pengurus
* **User Story:** Sebagai Warga, saya ingin mengajukan penyetoran sampah dengan memilih jenis sampah dan jumlah beratnya, dan sebagai Pengurus, saya ingin menyetujui atau menolak pengajuan setoran tersebut setelah memeriksa fisik sampah di posko, sehingga pencatatan lebih praktis dan saldo warga hanya bertambah setelah divalidasi.
* **Acceptance Criteria:**
  1. Hanya warga berstatus `Aktif` yang dapat mengajukan penyetoran sampah di aplikasi.
  2. Tersedia form pengajuan setoran di aplikasi warga untuk memilih kategori/jenis sampah serta mengisi jumlah berat (kg), dan sistem menampilkan kalkulasi estimasi nilai rupiah (`berat x harga_per_kg`).
  3. Pengajuan tersimpan dengan status `Menunggu Validasi` dan langsung muncul pada daftar antrean validasi setoran di dasbor Pengurus (lengkap dengan identitas warga, rincian kategori, berat, dan estimasi nilai).
  4. Pengurus memeriksa kesesuaian fisik sampah di posko (dapat dicari via Kode Unik QR atau nama warga), lalu menekan tombol aksi **Setujui** atau **Tolak**.
  5. Jika disetujui, status berubah menjadi `Disetujui`, saldo warga otomatis bertambah sebesar nilai konversi `1:1`, dan sistem mengirimkan **Notifikasi Spesifik User** rincian setoran disetujui ke aplikasi warga. Jika ditolak, saldo warga tidak berubah dan warga menerima notifikasi penolakan.

### 5. [US-05] [SP: 5] Pengurus Mengelola Aturan, Pengumuman & Broadcast WA
* **Role:** Pengurus
* **User Story:** Sebagai Pengurus, saya ingin mengatur parameter sistem (target saldo, jadwal pencairan) dan memublikasikan pengumuman melalui aplikasi serta WhatsApp, sehingga informasi penting langsung terbaca oleh warga (terutama lansia) maupun di dasbor aplikasi.
* **Acceptance Criteria:**
  1. Tersedia form pengaturan nominal minimum saldo pencairan dan rentang tanggal jadwal pencairan.
  2. Tersedia form input judul dan isi teks pengumuman beserta opsi *checkbox* **"Kirim notifikasi ke WhatsApp Warga"**.
  3. Pengaturan dan pengumuman berhasil disimpan dan langsung tampil di dasbor warga.
  4. Jika opsi WhatsApp dicentang, sistem memicu pengiriman pesan otomatis melalui **WhatsApp Gateway API** ke seluruh nomor WA warga yang berstatus `Aktif` (serta mengirim Push Notification ringkas ke aplikasi).

### 6. [US-06] [SP: 3] Warga Melihat Riwayat Setoran dan Saldo
* **Role:** Warga
* **User Story:** Sebagai Warga, saya ingin melihat riwayat setoran, Kartu QR identitas nasabah, dan total saldo, sehingga saya bisa memantau progres pencapaian target insentif.
* **Acceptance Criteria:**
  1. Menampilkan Kartu QR Code & Kode Unik Nasabah untuk digunakan saat setor sampah.
  2. Menampilkan daftar riwayat transaksi penyetoran beserta detail tanggal, jenis sampah, berat (kg), dan nilai rupiah.
  3. Menampilkan nominal total saldo saat ini serta indikator *progress bar* menuju target minimum pencairan.

### 7. [US-07] [SP: 5] Warga Mengajukan Klaim Tunai
* **Role:** Warga
* **User Story:** Sebagai Warga, saya ingin mengajukan klaim tunai, sehingga saldo saya dapat dicairkan menjadi uang tunai di posko pada jadwal yang ditentukan.
* **Acceptance Criteria:**
  1. Tombol klaim hanya aktif (*enabled*) jika akun berstatus `Aktif`, nominal saldo memenuhi target minimum, dan tanggal pengajuan berada di dalam rentang jadwal pencairan (`US-05`).
  2. Sistem menolak atau menonaktifkan (*disable*) tombol klaim jika syarat tidak terpenuhi.
  3. Pengajuan tersimpan dengan status `Menunggu Validasi` dan saldo otomatis terpotong setelah pengurus menyetujui pencairan tunai.

### 8. [US-08] [SP: 3] Pengurus Memvalidasi Klaim Tunai
* **Role:** Pengurus
* **User Story:** Sebagai Pengurus, saya ingin mengecek dan menyetujui pengajuan klaim insentif warga saat penyerahan uang tunai di posko, sehingga status pengajuan selesai dan saldo tabungan warga terpotong otomatis.
* **Acceptance Criteria:**
  1. Menampilkan daftar pengajuan klaim berstatus `Menunggu Validasi` lengkap dengan nama warga, jenis hunian, alamat, dan nomor pintu.
  2. Tersedia tombol aksi **Setujui** dan **Tolak**.
  3. Jika disetujui (setelah uang tunai diserahkan di posko), status berubah menjadi `Disetujui`, saldo warga otomatis terpotong sebesar nominal pencairan, dan warga menerima **Push Notification** konfirmasi pencairan.

### 9. [US-09] [SP: 5] Pengurus Melihat Laporan & Ekspor Statistik
* **Role:** Pengurus
* **User Story:** Sebagai Pengurus, saya ingin melihat laporan rekapitulasi bulanan dan mengekspornya, sehingga saya mudah membawa bukti rekapitulasi saat menyetor sampah fisik ke DLH dan mengarsipkan data.
* **Acceptance Criteria:**
  1. Terdapat filter periode bulan dan tahun.
  2. Menampilkan tabel rekapitulasi berat sampah (kg) per kategori, total nilai konversi (Rp), total klaim cair, dan visualisasi grafik.
  3. Tersedia tombol **"Ekspor PDF"** dan **"Ekspor Excel"** yang berhasil mengunduh dokumen rekapitulasi.

### 10. [US-10] [SP: 5] DLH Akses Agregat, Verifikasi dan Ekspor
* **Role:** DLH (Dinas Lingkungan Hidup)
* **User Story:** Sebagai pihak DLH, saya ingin melihat statistik agregat, memverifikasi kesesuaian timbangan saat serah terima sampah dan penyerahan dana tunai kepada pengurus, serta mengekspor dokumen berita acara, sehingga pengawasan wilayah dan pertanggungjawaban kas dapat diarsipkan dengan cepat.
* **Acceptance Criteria:**
  1. Dasbor memuat ringkasan data agregat kawasan per periode (Total Sampah Terkumpul dalam Kg, Total Nilai Konversi / Dana Tunai Dicairkan dalam Rp, Jumlah Nasabah Aktif, serta rincian per kategori sampah).
  2. Tersedia tombol aksi **"Verifikasi Laporan"** untuk menandai bahwa sampah fisik telah diterima DLH dan dana tunai telah diserahkan kepada pengurus (mencatat status `Terverifikasi` beserta waktu verifikasi).
  3. Tersedia tombol **"Ekspor PDF"** (format Berita Acara Serah Terima Sampah & Dana Tunai dengan kolom tanda tangan) dan **"Ekspor Excel"** (rekapitulasi tabular untuk audit tingkat dinas) yang berhasil mengunduh file.

### 11. [US-11] [SP: 3] Sistem Notifikasi Multi-Channel (Spesifik User & Broadcast Umum)
* **Role:** Pengguna (Warga, Pengurus, DLH)
* **User Story:** Sebagai Pengguna, saya ingin menerima notifikasi *real-time* baik yang ditujukan khusus ke akun saya maupun broadcast umum melalui kanal internal aplikasi (Laravel Echo/Broadcast) dan eksternal (WhatsApp Gateway), serta melihat riwayatnya di aplikasi, sehingga saya tidak tertinggal informasi transaksi maupun pengumuman posko.
* **Acceptance Criteria:**
  1. Sistem mendukung 2 tipe notifikasi: **Spesifik User** (kanal privat untuk verifikasi akun, setoran masuk, status klaim) dan **Broadcast Umum** (kanal publik untuk pengumuman posko/aturan bagi seluruh pengguna terkait).
  2. Pengiriman notifikasi internal berjalan secara *real-time* menggunakan **Laravel Broadcasting / Laravel Echo** dan tersimpan di database agar dapat diakses ulang di aplikasi.
  3. Sistem terintegrasi dengan kanal eksternal (**WhatsApp Gateway**) untuk meneruskan notifikasi broadcast pengumuman maupun notifikasi penting ke nomor WhatsApp pengguna aktif.
  4. Ikon lonceng notifikasi pada bilah atas (*AppBar*) menampilkan indikator/lencana jumlah belum dibaca, dan mengetuknya membuka daftar riwayat notifikasi beserta fitur tandai telah dibaca (*mark as read*).

---

## 4. Checklist Pengujian Akhir Alur End-to-End (UAT)

Gunakan skenario berurutan berikut saat melakukan pengujian akhir sistem:

1. **Registrasi & Verifikasi QR (`US-01` & `US-02`):**
   * Daftar dua akun warga baru: satu memilih `Rumah Biasa` dan satu memilih `Kontrakan/Kos` dengan `Nomor Pintu` berbeda pada alamat yang sama.
   * Login dengan salah satu akun dan pastikan halaman hanya menampilkan Kartu QR Code & Kode Unik (menu setor/klaim terkunci).
   * Login sebagai **Pengurus**, masukkan **Kode Unik QR** warga tersebut pada fitur verifikasi, aktifkan akun, dan pastikan **Push Notification** masuk ke akun warga.
2. **Master Harga & Penyetoran (`US-03` & `US-04`):**
   * Pengurus memperbarui harga kategori sampah (misal: Plastik Rp3.000/kg).
   * Warga aktif mengajukan setoran di aplikasi dengan memilih kategori Plastik dan berat 10 kg (estimasi Rp30.000, status `Menunggu Validasi`).
   * Pengurus membuka daftar pengajuan setoran, mencocokkan fisik sampah di posko, klik **Setujui**, dan memastikan saldo warga bertambah Rp30.000 serta **Push Notification** setoran disetujui masuk.
3. **Pelaporan Pengurus & Verifikasi Cash DLH (`US-09` & `US-10`):**
   * Pengurus membuka laporan periode berjalan dan mengunduh rekapitulasi.
   * Login sebagai **DLH**, periksa kecocokan angka agregat (10 kg / Rp30.000), klik **"Verifikasi Laporan"**, dan unduh Berita Acara PDF serta file Excel.
4. **Pengumuman Broadcast WA & Pencairan Warga (`US-05`, `US-06`, `US-07`, `US-08`):**
   * Pengurus mengatur minimum saldo (misal: Rp20.000) dan membuka rentang tanggal pencairan hari ini, lalu memublikasikan pengumuman dengan mencentang opsi **Kirim ke WhatsApp Warga**.
   * Pastikan pesan WhatsApp masuk ke nomor warga aktif dan Push Notification muncul di aplikasi.
   * Warga login, mengecek *progress bar* saldo (`US-06`), dan mengajukan klaim tunai (`US-07`).
   * Pengurus menyetujui klaim (`US-08`), memastikan saldo warga berkurang otomatis, dan Push Notification persetujuan terkirim.
5. **Notifikasi Multi-Channel Spesifik & Broadcast (`US-11`):**
   * Pengurus menyetujui pengajuan setoran warga (`US-04`) dan memastikan notifikasi **Spesifik User** terkirim *real-time* ke akun warga terkait (internal Laravel Echo/Broadcast & daftar lonceng), serta pengumuman (`US-05`) memicu notifikasi **Broadcast Umum** (internal aplikasi & eksternal WhatsApp Gateway).
   * Warga login, melihat indikator pada ikon lonceng AppBar, membuka daftar riwayat notifikasi, membaca pesan broadcast maupun personal, dan memastikan status berubah menjadi sudah dibaca.