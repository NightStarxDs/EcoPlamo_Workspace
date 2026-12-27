import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/auth_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_typography.dart';
import '../../widgets/eco_button.dart';
import '../../widgets/eco_illustration.dart';
import '../../widgets/eco_logo.dart';
import '../../widgets/eco_snackbar.dart';
import '../../widgets/eco_text_field.dart';
import 'register_success_screen.dart';

enum _TipeHunian { rumah, ruko, kos, kontrakan }

const Duration _kAnimBase = Duration(milliseconds: 220);
const Curve _kAnimCurve = Curves.easeOutCubic;

/// Screen: Registrasi Akun Warga (FR-01) · Warm & Alive Flagship
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _namaController = TextEditingController();
  final _whatsappController = TextEditingController();
  final _alamatController = TextEditingController();
  final _namaBangunanController = TextEditingController();
  final _nomorUnitController = TextEditingController();
  final _passwordController = TextEditingController();
  final AuthService _authService = AuthService();

  _TipeHunian? _tipeHunian;
  String? _selectedRt = 'RT 01';
  bool _isPasswordVisible = false;
  bool _isLoading = false;

  @override
  void dispose() {
    _namaController.dispose();
    _whatsappController.dispose();
    _alamatController.dispose();
    _namaBangunanController.dispose();
    _nomorUnitController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  String _tipeHunianValue(_TipeHunian tipe) => switch (tipe) {
        _TipeHunian.rumah => 'rumah',
        _TipeHunian.ruko => 'ruko',
        _TipeHunian.kos => 'kos',
        _TipeHunian.kontrakan => 'kontrakan',
      };

  String _tipeHunianLabel(_TipeHunian tipe) => switch (tipe) {
        _TipeHunian.rumah => 'Rumah (Milik Pribadi)',
        _TipeHunian.ruko => 'Ruko',
        _TipeHunian.kos => 'Kos',
        _TipeHunian.kontrakan => 'Kontrakan',
      };

  bool get _needsBangunan =>
      _tipeHunian != null && _tipeHunian != _TipeHunian.rumah;

  bool get _isUnitRequired =>
      _tipeHunian == _TipeHunian.kos || _tipeHunian == _TipeHunian.kontrakan;

  // ---------------- Validasi ----------------

  String? _validateNama(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Nama lengkap wajib diisi';
    }
    return null;
  }

  String? _validateWhatsapp(String? value) {
    final nomor = value?.trim() ?? '';
    if (nomor.isEmpty) {
      return 'Nomor WhatsApp wajib diisi';
    }
    if (!RegExp(r'^[0-9]+$').hasMatch(nomor)) {
      return 'Nomor WhatsApp hanya boleh berisi angka';
    }
    if (!nomor.startsWith('08')) {
      return 'Nomor WhatsApp harus diawali 08';
    }
    if (nomor.length < 10 || nomor.length > 13) {
      return 'Nomor WhatsApp harus 10–13 digit';
    }
    return null;
  }

  String? _validateAlamat(String? value) {
    if (value == null || value.trim().isEmpty) {
      return switch (_tipeHunian) {
        _TipeHunian.rumah => 'Blok & nomor rumah wajib diisi',
        _TipeHunian.ruko => 'Alamat atau blok ruko wajib diisi',
        _ => 'Alamat atau lokasi bangunan wajib diisi',
      };
    }
    return null;
  }

  String? _validateNomorUnit(String? value) {
    if (_isUnitRequired && (value == null || value.trim().isEmpty)) {
      return 'Nomor pintu, kamar, atau lantai wajib diisi';
    }
    return null;
  }

  String? _validateTipeHunian(_TipeHunian? value) {
    if (value == null) {
      return 'Tipe tempat tinggal wajib dipilih';
    }
    return null;
  }

  String? _validatePassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Kata sandi wajib diisi';
    }
    if (value.length < 8) {
      return 'Kata sandi minimal 8 karakter';
    }
    return null;
  }

  // ---------------- Aksi ----------------

  Future<void> _handleRegister() async {
    FocusScope.of(context).unfocus();

    if (!_formKey.currentState!.validate()) {
      HapticFeedback.vibrate();
      return;
    }

    final tipe = _tipeHunian!;
    setState(() => _isLoading = true);

    final rawAlamat = _alamatController.text.trim();
    final fullAlamat = _selectedRt != null && _selectedRt!.isNotEmpty
        ? '$rawAlamat, $_selectedRt / RW 08'
        : rawAlamat;

    final namaBangunan = _needsBangunan ? _namaBangunanController.text.trim() : '';
    final nomorUnit = _needsBangunan ? _nomorUnitController.text.trim() : '';

    final res = await _authService.register(
      namaLengkap: _namaController.text,
      noWhatsapp: _whatsappController.text,
      tipeHunian: _tipeHunianValue(tipe),
      alamat: fullAlamat,
      namaBangunan: namaBangunan.isNotEmpty ? namaBangunan : null,
      nomorUnit: nomorUnit.isNotEmpty ? nomorUnit : null,
      nomorHunian: nomorUnit.isNotEmpty
          ? (namaBangunan.isNotEmpty ? '$namaBangunan · $nomorUnit' : nomorUnit)
          : (namaBangunan.isNotEmpty ? namaBangunan : null),
      password: _passwordController.text,
    );

    if (!mounted) return;
    setState(() => _isLoading = false);

    if (res['success'] == true) {
      HapticFeedback.mediumImpact();

      // Auto-login: backend mengeluarkan token — langsung masuk dashboard
      // (layar menunggu verifikasi menampilkan QR registrasi).
      if (res['token'] != null) {
        Navigator.pushReplacementNamed(context, '/warga-dashboard');
        return;
      }

      final data = res['data'] is Map ? res['data'] : null;
      final nomorTiket = res['nomor_tiket'] ??
          data?['nomor_tiket'] ??
          'REG-PLM-${DateTime.now().millisecondsSinceEpoch.toString().substring(5)}';
      final idPengguna = data?['id_pengguna']?.toString();

      final ringkasanAlamat = [
        rawAlamat,
        if (namaBangunan.isNotEmpty) namaBangunan,
        if (nomorUnit.isNotEmpty) nomorUnit,
      ].join(' · ');

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) => RegisterSuccessScreen(
            namaLengkap: _namaController.text.trim(),
            noWhatsapp: _whatsappController.text.trim(),
            tipeHunian: _tipeHunianValue(tipe),
            alamat: ringkasanAlamat,
            rtRw: _selectedRt != null
                ? '$_selectedRt / RW 08'
                : 'RW 08 Plamo Garden',
            nomorTiket: nomorTiket.toString(),
            idPengguna: idPengguna,
            biayaPendaftaran: 'Rp 10.000',
          ),
        ),
      );
    } else {
      _showMessage(res['message'] ?? 'Pendaftaran gagal.', isError: true);
    }
  }

  void _goToLogin() {
    if (Navigator.canPop(context)) {
      Navigator.pop(context);
    } else {
      Navigator.pushReplacementNamed(context, '/login');
    }
  }

  void _showMessage(String message, {bool isError = false}) {
    showEcoSnack(
      context,
      message,
      kind: isError ? EcoSnackKind.error : EcoSnackKind.success,
    );
  }

  // ---------------- Tampilan ----------------

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.canvasWarm,
        body: SingleChildScrollView(
          child: Column(
            children: [
              _buildHeader(context),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 36),
                    child: _buildForm(),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final statusBarHeight = MediaQuery.paddingOf(context).top;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(24, statusBarHeight + 22, 24, 26),
      decoration: const BoxDecoration(gradient: AppColors.heroGradient),
      child: Column(
        children: [
          const EcoPlamoLogo(size: 64, withBackground: false),
          const SizedBox(height: 12),
          Text(
            'Pendaftaran Warga Baru',
            textAlign: TextAlign.center,
            style: AppTypography.displayBold(color: Colors.white),
          ),
          const SizedBox(height: 6),
          Text(
            'Bank Sampah Digital — Lingkungan RT/RW Plamo Garden',
            textAlign: TextAlign.center,
            style: AppTypography.slogan(
              color: Colors.white.withValues(alpha: 0.88),
            ).copyWith(fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 10),
          const EcoIllustration(
            asset: 'nature-benefits_ak6e',
            size: 64,
            fallbackIcon: Icons.nature_rounded,
            fallbackColor: Colors.white70,
            semanticsLabel: 'Ilustrasi manfaat sampah untuk alam',
          ),
        ],
      ),
    );
  }

  Widget _buildForm() {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildVerificationNoticeBanner(),
          const SizedBox(height: 20),

          EcoTextField(
            label: 'Nama Lengkap',
            hintText: 'Sesuai KTP / Nama panggilan',
            controller: _namaController,
            validator: _validateNama,
            isRequired: true,
            maxLength: 100,
          ),
          const SizedBox(height: 16),

          EcoTextField(
            label: 'Nomor WhatsApp',
            hintText: 'Contoh: 081234567890',
            controller: _whatsappController,
            keyboardType: TextInputType.phone,
            validator: _validateWhatsapp,
            isRequired: true,
            maxLength: 13,
          ),
          const SizedBox(height: 16),

          _buildTipeHunianField(),

          RepaintBoundary(
            child: AnimatedSwitcher(
              duration: reduceMotion ? Duration.zero : _kAnimBase,
              switchInCurve: _kAnimCurve,
              switchOutCurve: _kAnimCurve,
              child: _tipeHunian == null
                  ? const SizedBox.shrink()
                  : Column(
                      key: ValueKey(_tipeHunian),
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: 16),
                        EcoTextField(
                          label: switch (_tipeHunian!) {
                            _TipeHunian.rumah => 'Blok & Nomor Rumah',
                            _TipeHunian.ruko => 'Alamat / Blok Ruko',
                            _ => 'Alamat / Lokasi Bangunan',
                          },
                          hintText: switch (_tipeHunian!) {
                            _TipeHunian.rumah => 'Contoh: Blok B No. 12',
                            _TipeHunian.ruko => 'Contoh: Blok A No. 5',
                            _ => 'Contoh: Jl. Merapi Blok C No. 3',
                          },
                          controller: _alamatController,
                          validator: _validateAlamat,
                          isRequired: true,
                          maxLength: 200,
                        ),
                        if (_needsBangunan) ...[
                          const SizedBox(height: 16),
                          EcoTextField(
                            label: switch (_tipeHunian!) {
                              _TipeHunian.ruko => 'Nama Toko / Ruko',
                              _TipeHunian.kos => 'Nama Kos',
                              _TipeHunian.kontrakan =>
                                'Nama Kontrakan',
                              _ => 'Nama Bangunan',
                            },
                            hintText:
                                'Misal: Kos Putri Mawar atau Ruko Sumber Rezeki',
                            controller: _namaBangunanController,
                            isRequired: false,
                            maxLength: 100,
                          ),
                          const SizedBox(height: 16),
                          EcoTextField(
                            label: _isUnitRequired
                                ? 'Nomor Pintu / Kamar / Lantai'
                                : 'Nomor Pintu / Kamar / Lantai',
                            hintText: 'Misal: Pintu 04, Kamar 2B, Lt. 2',
                            controller: _nomorUnitController,
                            validator: _validateNomorUnit,
                            isRequired: _isUnitRequired,
                            maxLength: 50,
                          ),
                        ],
                        const SizedBox(height: 16),
                        _buildRtField(),
                      ],
                    ),
            ),
          ),

          const SizedBox(height: 16),
          EcoTextField(
            label: 'Kata Sandi',
            hintText: 'Buat kata sandi (min. 8 karakter)',
            controller: _passwordController,
            obscureText: !_isPasswordVisible,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _handleRegister(),
            validator: _validatePassword,
            isRequired: true,
            maxLength: 128,
            suffixIcon: IconButton(
              tooltip: _isPasswordVisible
                  ? 'Sembunyikan kata sandi'
                  : 'Tampilkan kata sandi',
              icon: Icon(
                _isPasswordVisible
                    ? Icons.visibility_rounded
                    : Icons.visibility_off_rounded,
                color: AppColors.textSecondary,
                size: 20,
              ),
              onPressed: () {
                HapticFeedback.lightImpact();
                setState(() => _isPasswordVisible = !_isPasswordVisible);
              },
            ),
          ),

          const SizedBox(height: 18),
          const Divider(height: 1, color: AppColors.line),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.payments_outlined,
                    size: 18,
                    color: AppColors.accentGreen,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Biaya Kas Pendaftaran Posko',
                    style: AppTypography.caption(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
              Text(
                'Rp 10.000',
                style: AppTypography.bodyMedium(
                  color: AppColors.accentGreen,
                ).copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 22),

          EcoPrimaryButton(
            text: 'Daftar & Ambil Tiket Posko',
            height: 50,
            borderRadius: 50,
            backgroundColor: AppColors.accentGreen,
            isLoading: _isLoading,
            onPressed: _handleRegister,
          ),
          const SizedBox(height: 16),
          _buildLoginLink(),
        ],
      ),
    );
  }

  Widget _buildVerificationNoticeBanner() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceCeramic,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.verified_user_rounded,
            color: AppColors.accentGreen,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Alur Verifikasi RT/RW',
                  style: AppTypography.bodyMedium(
                    color: AppColors.textPrimary,
                  ).copyWith(fontWeight: FontWeight.w700, fontSize: 13),
                ),
                const SizedBox(height: 2),
                Text(
                  'Setelah mendaftar, Anda akan mendapat nomor tiket untuk verifikasi domisili & pembayaran kas posko.',
                  style: AppTypography.caption(
                    color: AppColors.textSecondary,
                  ).copyWith(height: 1.4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRtField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Wilayah RT (Rukun Tetangga)', style: AppTypography.formLabel()),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          initialValue: _selectedRt,
          decoration: InputDecoration(
            hintText: 'Pilih Wilayah RT',
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 14,
            ),
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.border, width: 1),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.border, width: 1),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(
                color: AppColors.accentGreen,
                width: 1.5,
              ),
            ),
          ),
          style: AppTypography.formInput(),
          items: const [
            DropdownMenuItem(value: 'RT 01', child: Text('RT 01 / RW 08')),
            DropdownMenuItem(value: 'RT 02', child: Text('RT 02 / RW 08')),
            DropdownMenuItem(value: 'RT 03', child: Text('RT 03 / RW 08')),
            DropdownMenuItem(value: 'RT 04', child: Text('RT 04 / RW 08')),
            DropdownMenuItem(value: 'RT 05', child: Text('RT 05 / RW 08')),
          ],
          onChanged: (val) => setState(() => _selectedRt = val),
        ),
      ],
    );
  }

  Widget _buildTipeHunianField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Tipe Tempat Tinggal', style: AppTypography.formLabel()),
        const SizedBox(height: 8),
        DropdownButtonFormField<_TipeHunian>(
          initialValue: _tipeHunian,
          decoration: InputDecoration(
            hintText: 'Pilih tipe tempat tinggal',
            hintStyle: AppTypography.formHint(),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 14,
            ),
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.border, width: 1),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.border, width: 1),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(
                color: AppColors.accentGreen,
                width: 1.5,
              ),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.error, width: 1),
            ),
            focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.error, width: 1.5),
            ),
          ),
          style: AppTypography.formInput(),
          validator: _validateTipeHunian,
          items: [
            for (final tipe in _TipeHunian.values)
              DropdownMenuItem(
                value: tipe,
                child: Text(_tipeHunianLabel(tipe)),
              ),
          ],
          onChanged: (value) {
            HapticFeedback.selectionClick();
            setState(() {
              _tipeHunian = value;
              if (value == _TipeHunian.rumah) {
                _namaBangunanController.clear();
                _nomorUnitController.clear();
              }
            });
          },
        ),
      ],
    );
  }

  Widget _buildLoginLink() {
    return Center(
      child: InkWell(
        borderRadius: BorderRadius.circular(50),
        onTap: _isLoading ? null : _goToLogin,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: RichText(
            text: TextSpan(
              text: 'Sudah punya akun? ',
              style: AppTypography.bodyMedium(color: AppColors.textSecondary),
              children: [
                TextSpan(
                  text: 'Masuk di sini',
                  style: AppTypography.bodyMedium(
                    color: AppColors.accentGreen,
                  ).copyWith(
                    fontWeight: FontWeight.w700,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
