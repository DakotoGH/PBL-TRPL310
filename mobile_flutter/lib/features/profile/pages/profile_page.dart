import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../auth/auth_service.dart';
import '../../../shared/widgets/app_brand_header.dart';
import '../../../shared/widgets/app_bottom_navigation.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  static const _page = Color(0xFFF7F8FC);
  static const _navy = Color(0xFF141D32);
  static const _ink = Color(0xFF17243A);
  static const _muted = Color(0xFF66738A);
  static const _pale = Color(0xFFEDF2FF);
  static const _line = Color(0xFFE8EBF2);
  static const _gold = Color(0xFFFFB62E);
  static const _red = Color(0xFFD83B3B);

  bool _isSigningOut = false;

  User? get _user => FirebaseAuth.instance.currentUser;

  bool get _isGuest => _user == null || _user!.isAnonymous;

  String get _displayName {
    if (_isGuest) return 'Pengunjung Tamu';

    final name = _user?.displayName?.trim();
    if (name != null && name.isNotEmpty) return name;

    final emailName = _user?.email?.split('@').first.trim();
    if (emailName != null && emailName.isNotEmpty) return emailName;

    return 'Pengguna V-EduMatch';
  }

  String get _accountDescription {
    if (_isGuest) return 'Jelajahi tanpa akun';
    return _user?.email ?? 'Akun V-EduMatch';
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: _navy,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _leaveProfile() async {
    setState(() => _isSigningOut = true);
    try {
      await AuthService.signOut();
      if (!mounted) return;
      Navigator.pushNamedAndRemoveUntil(context, '/welcome', (route) => false);
    } catch (_) {
      if (mounted) _showMessage('Tidak bisa keluar. Coba lagi.');
    } finally {
      if (mounted) setState(() => _isSigningOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _page,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _topBar(),
                        const SizedBox(height: 18),
                        _profileSummary(),
                        const SizedBox(height: 14),
                        _primaryButton(),
                        const SizedBox(height: 24),
                        _sectionHeading(),
                        const SizedBox(height: 10),
                        _worksEmptyState(),
                        const SizedBox(height: 24),
                        const Text(
                          'Lainnya',
                          style: TextStyle(
                            color: _ink,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 10),
                        _otherOptions(),
                        const SizedBox(height: 16),
                        _signOutButton(),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const AppBottomNavigation(selectedIndex: 3),
          ],
        ),
      ),
    );
  }

  Widget _topBar() {
    return const AppBrandHeader(sectionLabel: 'Profil');
  }

  Widget _profileSummary() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 27,
                backgroundColor: const Color(0xFFDDE8FF),
                child: Text(
                  _displayName[0].toUpperCase(),
                  style: const TextStyle(
                    color: _ink,
                    fontWeight: FontWeight.w800,
                    fontSize: 20,
                  ),
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _ink,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _accountDescription,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: _muted, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Row(
            children: [
              Expanded(
                child: _ProfileStatistic(value: '—', label: 'Karya'),
              ),
              SizedBox(width: 8),
              Expanded(
                child: _ProfileStatistic(value: '—', label: 'Suka'),
              ),
              SizedBox(width: 8),
              Expanded(
                child: _ProfileStatistic(value: '—', label: 'Disimpan'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _primaryButton() {
    if (_isGuest) {
      return SizedBox(
        width: double.infinity,
        height: 52,
        child: ElevatedButton.icon(
          onPressed: () => Navigator.pushNamed(context, '/login'),
          icon: const Icon(Icons.login_rounded, size: 20),
          label: const Text('Masuk untuk Mengelola Profil'),
          style: ElevatedButton.styleFrom(
            backgroundColor: _navy,
            foregroundColor: Colors.white,
            elevation: 1,
            textStyle: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
      );
    }

    return SizedBox(
      width: double.infinity,
      height: 52,
      child: ElevatedButton.icon(
        onPressed: () => _showMessage('Form pengajuan karya segera tersedia.'),
        icon: const Icon(Icons.add_circle_outline, color: _gold, size: 20),
        label: const Text('Ajukan Karya Baru'),
        style: ElevatedButton.styleFrom(
          backgroundColor: _navy,
          foregroundColor: Colors.white,
          elevation: 1,
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }

  Widget _sectionHeading() {
    return Row(
      children: [
        const Text(
          'Karya Saya',
          style: TextStyle(
            color: _ink,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
        const Spacer(),
        Text(
          _isGuest ? 'Mode tamu' : 'Virtual Expo',
          style: const TextStyle(
            color: Color(0xFF9A6500),
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }

  Widget _worksEmptyState() {
    final title = _isGuest
        ? 'Masuk untuk melihat karya pribadi'
        : 'Karya pribadi belum dapat ditampilkan';
    final description = _isGuest
        ? 'Karya dan aktivitas akun akan tersedia setelah kamu masuk.'
        : 'Data karya belum terhubung dengan identitas akun di database.';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
      decoration: _cardDecoration(),
      child: Column(
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: const BoxDecoration(
              color: _pale,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.work_outline_rounded,
              color: _muted,
              size: 30,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _ink,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            description,
            textAlign: TextAlign.center,
            style: const TextStyle(color: _muted, fontSize: 13, height: 1.45),
          ),
        ],
      ),
    );
  }

  Widget _otherOptions() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      decoration: _cardDecoration(),
      child: Column(
        children: [
          _menuRow(
            Icons.bookmark_border_rounded,
            'Tersimpan',
            'Koleksi karya yang kamu simpan',
          ),
          const Divider(height: 1, color: _line),
          _menuRow(
            Icons.auto_awesome_outlined,
            'Minat Saya',
            'Preferensi bidang dan teknologi',
          ),
          const Divider(height: 1, color: _line),
          _menuRow(
            Icons.history_rounded,
            'Aktivitas',
            'Riwayat aktivitas dan karya',
          ),
        ],
      ),
    );
  }

  Widget _menuRow(IconData icon, String title, String subtitle) {
    return InkWell(
      onTap: () => _showMessage('Fitur $title segera tersedia.'),
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: _pale,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: _ink, size: 21),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: _muted, fontSize: 12),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: _muted, size: 22),
          ],
        ),
      ),
    );
  }

  Widget _signOutButton() {
    return SizedBox(
      width: double.infinity,
      height: 50,
      child: TextButton.icon(
        onPressed: _isSigningOut ? null : _leaveProfile,
        icon: _isSigningOut
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2, color: _red),
              )
            : Icon(
                _isGuest ? Icons.home_outlined : Icons.logout_rounded,
                size: 19,
              ),
        label: Text(_isGuest ? 'Kembali ke Halaman Awal' : 'Keluar'),
        style: TextButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: _red,
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }

  BoxDecoration _cardDecoration() {
    return BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      boxShadow: const [
        BoxShadow(
          color: Color(0x080F2340),
          blurRadius: 12,
          offset: Offset(0, 3),
        ),
      ],
    );
  }
}

class _ProfileStatistic extends StatelessWidget {
  final String value;
  final String label;

  const _ProfileStatistic({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 52,
      decoration: BoxDecoration(
        color: _ProfilePageState._pale,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            value,
            style: const TextStyle(
              color: _ProfilePageState._ink,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(
              color: _ProfilePageState._muted,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }
}
