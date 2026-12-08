import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../auth/auth_service.dart';
import '../../works/data/work_repository.dart';
import '../../../shared/widgets/app_brand_header.dart';
import '../../../shared/widgets/app_bottom_navigation.dart';
import '../../../shared/utils/admin_website_launcher.dart';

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
  static const _adminWebsiteUrl = String.fromEnvironment(
    'ADMIN_WEB_URL',
    defaultValue: 'http://127.0.0.1:8000/admin/',
  );

  bool _isSigningOut = false;
  bool _isAdmin = false;
  bool _roleLoaded = false;
  bool _isLoadingRole = false;
  bool _isProfileEmailVisible = false;
  String? _roleError;
  final WorkRepository _worksRepository = WorkRepository();

  User? get _user => FirebaseAuth.instance.currentUser;

  bool get _isGuest => _user == null || _user!.isAnonymous;

  bool get _hasProfileEmail {
    final email = _user?.email?.trim();
    return email != null && email.isNotEmpty;
  }

  @override
  void initState() {
    super.initState();
    _loadAccountRole();
  }

  @override
  void dispose() {
    _worksRepository.dispose();
    super.dispose();
  }

  Future<void> _loadAccountRole() async {
    if (_isLoadingRole) return;
    if (_isGuest) {
      if (mounted) {
        setState(() {
          _isAdmin = false;
          _roleLoaded = true;
          _roleError = null;
        });
      }
      return;
    }

    if (mounted) {
      setState(() {
        _isLoadingRole = true;
        _roleError = null;
      });
    }
    try {
      final isAdmin = await _worksRepository.isCurrentUserAdmin();
      if (mounted) {
        setState(() {
          _isAdmin = isAdmin;
          _roleLoaded = true;
          _roleError = null;
        });
      }
    } catch (error) {
      // Keep the profile usable if the API is offline; privileged actions
      // remain protected and are checked again on the server.
      if (mounted) {
        setState(() {
          _roleLoaded = false;
          _roleError = error.toString();
        });
      }
    } finally {
      if (mounted) setState(() => _isLoadingRole = false);
    }
  }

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

  String get _maskedProfileEmail {
    final email = _user?.email?.trim();
    if (email == null || email.isEmpty) return 'Akun V-EduMatch';

    final separator = email.lastIndexOf('@');
    if (separator <= 0 || separator == email.length - 1) {
      final visibleLength = email.length == 1 ? 1 : 2;
      return '${email.substring(0, visibleLength)}******';
    }

    final localPart = email.substring(0, separator);
    final visibleLength = localPart.length == 1 ? 1 : 2;
    return '${localPart.substring(0, visibleLength)}******${email.substring(separator)}';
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

  Future<void> _openAdminWebsite() async {
    try {
      final opened = await openAdminWebsite(() async {
        final ticket = await _worksRepository.createAdminLoginTicket();
        return Uri.parse(_adminWebsiteUrl)
            .replace(fragment: 'ticket=$ticket')
            .toString();
      });
      if (!mounted) return;
      if (!opened) {
        _showMessage(
          'Website Admin tidak bisa dibuka. Periksa alamat ADMIN_WEB_URL.',
        );
      }
    } catch (error) {
      if (mounted) {
        _showMessage(error.toString().replaceFirst('Exception: ', ''));
      }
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
                        _viewWorksCard(),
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
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: _ink,
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        _accountRoleBadge(),
                      ],
                    ),
                    const SizedBox(height: 4),
                    if (_isGuest || !_hasProfileEmail)
                      Text(
                        _accountDescription,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: _muted, fontSize: 13),
                      )
                    else
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              _isProfileEmailVisible
                                  ? _accountDescription
                                  : _maskedProfileEmail,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: _muted,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: () => setState(
                              () => _isProfileEmailVisible =
                                  !_isProfileEmailVisible,
                            ),
                            tooltip: _isProfileEmailVisible
                                ? 'Sembunyikan email'
                                : 'Tampilkan email',
                            icon: Icon(
                              _isProfileEmailVisible
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                              color: _muted,
                              size: 19,
                            ),
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 32,
                              minHeight: 32,
                            ),
                          ),
                        ],
                      ),
                    if (_roleError != null) ...[
                      const SizedBox(height: 6),
                      InkWell(
                        onTap: _loadAccountRole,
                        borderRadius: BorderRadius.circular(8),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Text(
                            'Role belum tersinkron. Ketuk untuk coba lagi. ${_roleError!}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xFF9A6500),
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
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

  Widget _accountRoleBadge() {
    final label = _isGuest
        ? 'TAMU'
        : _isAdmin
        ? 'ADMIN'
        : _isLoadingRole
        ? 'CEK...'
        : _roleError != null
        ? 'CEK LAGI'
        : _roleLoaded
        ? 'PENGGUNA'
        : 'AKUN';
    final color = _isAdmin ? const Color(0xFFFFF0D5) : _pale;
    final foreground = _isAdmin ? const Color(0xFF9A6500) : _muted;
    return InkWell(
      onTap: _roleError == null || _isLoadingRole ? null : _loadAccountRole,
      borderRadius: BorderRadius.circular(20),
      child: Tooltip(
        message: _roleError == null
            ? label
            : 'Periksa koneksi API dan coba lagi',
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: foreground,
              fontSize: 9,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.3,
            ),
          ),
        ),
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

  Widget _viewWorksCard() {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: _openMyWorks,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: _cardDecoration(),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: _pale,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.work_outline_rounded,
                  color: _ink,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Lihat Karya Saya',
                      style: TextStyle(
                        color: _ink,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Karya unggahanmu yang telah disetujui admin',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: _muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: _muted, size: 22),
            ],
          ),
        ),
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
            onTap: _openSavedWorks,
          ),
          const Divider(height: 1, color: _line),
          _menuRow(
            Icons.notifications_none_rounded,
            'Notifikasi',
            'Pemberitahuan tentang karya dan akun',
            onTap: _openNotifications,
          ),
          const Divider(height: 1, color: _line),
          _menuRow(
            Icons.history_rounded,
            'Aktivitas',
            'Riwayat aktivitas dan karya',
            onTap: _openActivity,
          ),
          if (_isAdmin) ...[
            const Divider(height: 1, color: _line),
            _menuRow(
              Icons.language_rounded,
              'Website Admin',
              'Buka dashboard pengelolaan karya dan booth',
              onTap: _openAdminWebsite,
            ),
          ],
        ],
      ),
    );
  }

  void _openMyWorks() {
    if (_isGuest) {
      _showLoginPrompt(
        'Masuk untuk melihat karya yang kamu unggah dan disetujui admin.',
      );
      return;
    }

    _showMessage(
      'Daftar karya pribadimu akan tersedia setelah pengajuan karya diaktifkan.',
    );
  }

  void _openSavedWorks() {
    if (_isGuest) {
      _showLoginPrompt('Masuk untuk melihat koleksi karya yang kamu simpan.');
      return;
    }

    _showMessage('Koleksi karya tersimpan segera tersedia.');
  }

  void _openActivity() {
    if (_isGuest) {
      _showLoginPrompt('Masuk untuk melihat riwayat aktivitas akunmu.');
      return;
    }

    _showMessage('Riwayat aktivitas akun segera tersedia.');
  }

  Future<void> _showLoginPrompt(String description) async {
    final shouldLogin = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.lock_outline_rounded, color: _navy),
        title: const Text('Masuk untuk melanjutkan'),
        content: Text(description),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Nanti'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Masuk'),
          ),
        ],
      ),
    );

    if (shouldLogin == true && mounted) {
      Navigator.pushNamed(context, '/login');
    }
  }

  Future<void> _openNotifications() async {
    if (_isGuest) {
      await _showLoginPrompt('Masuk untuk melihat notifikasi karya dan akun.');
      return;
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.72,
        ),
        decoration: const BoxDecoration(
          color: _page,
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFFD5D9E2),
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
                ),
                const SizedBox(height: 17),
                const Text(
                  'Notifikasi',
                  style: TextStyle(
                    color: _ink,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: FutureBuilder<List<Map<String, dynamic>>>(
                    future: _worksRepository.fetchNotifications(),
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      if (snapshot.hasError) {
                        return const Center(
                          child: Text(
                            'Notifikasi belum bisa dimuat. Coba lagi nanti.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: _muted),
                          ),
                        );
                      }
                      final notifications = snapshot.data ?? const [];
                      if (notifications.isEmpty) {
                        return const Center(
                          child: Text(
                            'Belum ada notifikasi.',
                            style: TextStyle(color: _muted),
                          ),
                        );
                      }
                      return ListView.separated(
                        itemCount: notifications.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 9),
                        itemBuilder: (context, index) {
                          final notification = notifications[index];
                          final date = notification['created_at']?.toString();
                          return Container(
                            padding: const EdgeInsets.all(14),
                            decoration: _cardDecoration(),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  notification['title']?.toString() ??
                                      'Notifikasi',
                                  style: const TextStyle(
                                    color: _ink,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  notification['message']?.toString() ?? '',
                                  style: const TextStyle(
                                    color: _muted,
                                    fontSize: 13,
                                    height: 1.4,
                                  ),
                                ),
                                if (date != null && date.isNotEmpty) ...[
                                  const SizedBox(height: 7),
                                  Text(
                                    date,
                                    style: const TextStyle(
                                      color: _muted,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _menuRow(
    IconData icon,
    String title,
    String subtitle, {
    bool enabled = true,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: enabled
          ? (onTap ?? () => _showMessage('Fitur $title segera tersedia.'))
          : null,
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
              child: Icon(icon, color: enabled ? _ink : _muted, size: 21),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: enabled ? _ink : _muted,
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
            Icon(
              enabled
                  ? Icons.chevron_right_rounded
                  : Icons.lock_outline_rounded,
              color: _muted,
              size: enabled ? 22 : 17,
            ),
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
