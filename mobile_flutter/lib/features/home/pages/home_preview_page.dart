import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../shared/widgets/app_brand_header.dart';
import '../../../shared/widgets/app_bottom_navigation.dart';
import '../../../shared/widgets/quick_tag_strip.dart';
import '../../works/data/work_repository.dart';
import '../../works/models/work_detail_data.dart';
import '../../works/pages/work_detail_page.dart';

class HomePreviewPage extends StatefulWidget {
  final bool isGuest;

  const HomePreviewPage({super.key, this.isGuest = true});

  @override
  State<HomePreviewPage> createState() => _HomePreviewPageState();
}

class _HomePreviewPageState extends State<HomePreviewPage> {
  static const _ink = Color(0xFF17243A);
  static const _muted = Color(0xFF68768C);
  static const _pale = Color(0xFFE8EFFF);

  final _worksRepository = WorkRepository();
  final Set<String> _savedWorks = {};
  final Set<String> _likedWorks = {};
  final List<WorkDetailData> _works = [];
  StreamSubscription<User?>? _authSubscription;
  Timer? _refreshTimer;
  bool _isLoading = true;
  bool _isRefreshing = false;
  int _loadRequestSequence = 0;
  String? _loadError;
  String? _historyUid;
  List<String> _recentTags = [];
  static const _recommendedTags = [
    'Aplikasi Web',
    'Aplikasi Mobile',
    'Kecerdasan Buatan',
    'Basis Data',
    'Flutter',
  ];

  @override
  void initState() {
    super.initState();
    _loadWorks();
    _authSubscription = FirebaseAuth.instance.authStateChanges().listen(
      _loadRecentTagsForUser,
    );
    _refreshTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _loadWorks(),
    );
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _authSubscription?.cancel();
    _worksRepository.dispose();
    super.dispose();
  }

  bool get _isGuest =>
      widget.isGuest || FirebaseAuth.instance.currentUser == null;

  String get _userName {
    final user = FirebaseAuth.instance.currentUser;
    final displayName = user?.displayName?.trim();
    if (displayName != null && displayName.isNotEmpty) return displayName;
    return user?.email?.split('@').first ?? 'Pengunjung Tamu';
  }

  String _workKey(WorkDetailData work) =>
      work.id.isEmpty ? work.title : work.id;

  Future<void> _loadWorks({bool announce = false, bool force = false}) async {
    if (!mounted || (_isRefreshing && !force)) return;
    final requestSequence = ++_loadRequestSequence;
    setState(() {
      _isRefreshing = true;
      if (_works.isEmpty) _isLoading = true;
    });

    try {
      final works = await _worksRepository.fetchApprovedWorks();
      if (!mounted || requestSequence != _loadRequestSequence) return;
      setState(() {
        _works
          ..clear()
          ..addAll(works);
        _loadError = null;
      });
      if (announce) _message('Beranda diperbarui dari database.');
    } catch (error) {
      if (!mounted || requestSequence != _loadRequestSequence) return;
      setState(() => _loadError = error.toString());
      if (announce) _message('Belum bisa memuat karya. Periksa server API.');
    } finally {
      if (mounted && requestSequence == _loadRequestSequence) {
        setState(() {
          _isLoading = false;
          _isRefreshing = false;
        });
      }
    }
  }

  void _message(String text) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(text),
        backgroundColor: _ink,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  List<String> get _quickTags => _recentTags.isEmpty
      ? _recommendedTags
      : _recentTags.take(5).toList(growable: false);

  void _loadRecentTagsForUser(User? user) {
    final eligibleUser = user == null || user.isAnonymous ? null : user;
    final uid = eligibleUser?.uid;
    _historyUid = uid;
    if (mounted) setState(() => _recentTags = []);
    if (uid != null) unawaited(_fetchRecentTags(uid));
  }

  Future<void> _fetchRecentTags(String uid) async {
    try {
      final tags = await _worksRepository.fetchRecentTags();
      if (!mounted || _historyUid != uid) return;
      setState(() => _recentTags = tags.take(5).toList(growable: false));
    } catch (_) {
      // Keep the default recommendations visible if tag history is offline.
    }
  }

  Future<void> _openWorkDetail(WorkDetailData work) async {
    final result = await Navigator.push<WorkDetailResult>(
      context,
      MaterialPageRoute(
        builder: (_) => WorkDetailPage(
          work: work,
          isSaved: _savedWorks.contains(_workKey(work)),
          isLiked: _likedWorks.contains(_workKey(work)),
        ),
      ),
    );
    if (!mounted || result == null) return;
    if (result.isDeleted) {
      await _loadWorks(force: true);
      return;
    }
    setState(() {
      if (result.isSaved) {
        _savedWorks.add(_workKey(work));
      } else {
        _savedWorks.remove(_workKey(work));
      }
      if (result.isLiked) {
        _likedWorks.add(_workKey(work));
      } else {
        _likedWorks.remove(_workKey(work));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FC),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 18),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _topBar(),
                        const SizedBox(height: 14),
                        const Text(
                          'Karya Mahasiswa',
                          style: TextStyle(
                            color: _ink,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 3),
                        const Text(
                          'Temukan ide dan inovasi dari berbagai bidang.',
                          style: TextStyle(color: _muted, fontSize: 14),
                        ),
                        const SizedBox(height: 12),
                        _greetingCard(),
                        const SizedBox(height: 10),
                        _searchBar(),
                        const SizedBox(height: 7),
                        _quickTagChips(),
                        const SizedBox(height: 12),
                        _expoBanner(),
                        const SizedBox(height: 15),
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Karya terbaru  ✨',
                                style: TextStyle(
                                  color: _ink,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Muat ulang rekomendasi',
                              onPressed: _isRefreshing
                                  ? null
                                  : () => _loadWorks(announce: true),
                              icon: _isRefreshing
                                  ? const SizedBox.square(
                                      dimension: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.autorenew_rounded),
                              color: const Color(0xFF9A6A00),
                              style: IconButton.styleFrom(
                                backgroundColor: _pale,
                                fixedSize: const Size(34, 34),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Karya terbaru yang sudah disetujui',
                          style: TextStyle(color: _muted, fontSize: 12),
                        ),
                        const SizedBox(height: 9),
                        _worksFeed(),
                        const SizedBox(height: 8),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const AppBottomNavigation(selectedIndex: 0),
          ],
        ),
      ),
    );
  }

  Widget _topBar() {
    return AppBrandHeader(
      sectionLabel: 'Beranda',
      onProfileTap: () => Navigator.pushNamed(context, '/profile'),
    );
  }

  Widget _greetingCard() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _pale,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        children: [
          const CircleAvatar(
            radius: 18,
            backgroundColor: Color(0xFFFFE4C0),
            child: Icon(
              Icons.waving_hand_rounded,
              color: Color(0xFFE89A28),
              size: 20,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _isGuest ? 'Halo, Pengunjung Tamu' : 'Halo, $_userName',
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  _isGuest
                      ? 'Simpan karya favorit dengan akunmu'
                      : 'Temukan karya yang sesuai minatmu',
                  style: const TextStyle(color: _muted, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(width: 5),
          SizedBox(
            height: 40,
            child: ElevatedButton(
              onPressed: () => Navigator.pushNamed(
                context,
                _isGuest ? '/login' : '/profile',
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: _ink,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              child: Text(
                _isGuest ? 'Masuk Akun' : 'Profil',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _searchBar() {
    return Row(
      children: [
        Expanded(
          child: TextField(
            readOnly: true,
            showCursor: false,
            onTap: _openExploreSearch,
            decoration: InputDecoration(
              hintText: 'Cari karya, tag, teknologi...',
              hintStyle: const TextStyle(color: _muted, fontSize: 14),
              prefixIcon: const Icon(Icons.search_rounded, size: 18),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(11),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        const SizedBox(width: 7),
        IconButton(
          tooltip: 'Cari dan filter',
          onPressed: _openExploreFilters,
          icon: const Icon(Icons.tune_rounded),
          style: IconButton.styleFrom(backgroundColor: Colors.white),
        ),
      ],
    );
  }

  void _openExploreSearch() {
    Navigator.pushNamed(
      context,
      '/explore',
      arguments: const {'openSearch': true},
    );
  }

  void _openExploreFilters() {
    Navigator.pushNamed(
      context,
      '/explore',
      arguments: const {'openFilters': true},
    );
  }

  Future<void> _openExploreWithTag(String tag) async {
    final user = FirebaseAuth.instance.currentUser;
    await Navigator.pushNamed(context, '/explore', arguments: {'tag': tag});
    if (user != null && !user.isAnonymous && mounted) {
      await _fetchRecentTags(user.uid);
    }
  }

  Widget _quickTagChips() {
    return QuickTagStrip(
      heading: _recentTags.isEmpty ? 'Rekomendasi tag' : 'Tag terakhir dicari',
      tags: _quickTags,
      onTagTap: _openExploreWithTag,
    );
  }

  Widget _expoBanner() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF17243A), Color(0xFF506583)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '✦ DALAM PENGEMBANGAN • SEGERA HADIR',
            style: TextStyle(
              color: Color(0xFFFFD77A),
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 5),
          const Text(
            'Jelajahi Expo dalam Ruang Virtual 3D',
            style: TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Berkeliling booth pameran inovasi mahasiswa dengan pengalaman interaktif.',
            style: TextStyle(
              color: Color(0xFFD9E1EE),
              fontSize: 13,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 7),
          OutlinedButton.icon(
            onPressed: () => _message('Ruang 3D segera hadir.'),
            icon: const Icon(Icons.lock_outline_rounded, size: 16),
            label: const Text('Segera Hadir'),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: const BorderSide(color: Color(0x66FFFFFF)),
              visualDensity: VisualDensity.compact,
              textStyle: const TextStyle(fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _worksFeed() {
    if (_isLoading && _works.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 32),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_works.isEmpty) {
      return _feedMessage(
        icon: _loadError == null
            ? Icons.inbox_outlined
            : Icons.cloud_off_outlined,
        title: _loadError == null
            ? 'Belum ada karya yang disetujui'
            : 'Karya belum bisa dimuat',
        message: _loadError ?? 'Karya yang disetujui akan tampil di sini.',
        showRetry: _loadError != null,
      );
    }

    return Column(
      children: [
        for (var index = 0; index < _works.length; index++) ...[
          _workCard(_works[index]),
          if (index != _works.length - 1) const SizedBox(height: 10),
        ],
      ],
    );
  }

  Widget _feedMessage({
    required IconData icon,
    required String title,
    required String message,
    bool showRetry = false,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Icon(icon, color: _muted, size: 32),
          const SizedBox(height: 9),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _ink,
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: _muted, fontSize: 13, height: 1.4),
          ),
          if (showRetry) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _isRefreshing
                  ? null
                  : () => _loadWorks(announce: true),
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Coba lagi'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _workCard(WorkDetailData work) {
    final workKey = _workKey(work);
    final isLiked = _likedWorks.contains(workKey);
    final isSaved = _savedWorks.contains(workKey);

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
            color: Color(0x080F2340),
            blurRadius: 9,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 2.05,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (work.posterUrl == null)
                  _posterFallback(work)
                else
                  Image.network(
                    work.posterUrl!,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => _posterFallback(work),
                  ),
                Positioned(
                  top: 12,
                  left: 12,
                  child: _categoryChip(work.category, dark: true),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 13, 16, 15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${work.owner} • ${work.year}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFF9A6A00),
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (work.viewCount > 0) ...[
                      const Icon(
                        Icons.visibility_outlined,
                        color: Color(0xFF8B929E),
                        size: 14,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${work.viewCount} Dilihat',
                        style: const TextStyle(
                          color: Color(0xFF8B929E),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  work.title,
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 18,
                    height: 1.25,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  work.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _muted,
                    fontSize: 14,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 9),
                Wrap(
                  spacing: 6,
                  runSpacing: 5,
                  children: work.tags.map(_tagChip).toList(),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: ElevatedButton.icon(
                          onPressed: () => _openWorkDetail(work),
                          iconAlignment: IconAlignment.end,
                          icon: const Icon(
                            Icons.arrow_forward_rounded,
                            size: 17,
                          ),
                          label: const Text('Lihat Detail Karya'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.black,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            textStyle: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _workActionButton(
                      icon: isLiked
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      color: isLiked ? const Color(0xFFE35265) : _muted,
                      tooltip: isLiked ? 'Batal suka' : 'Suka karya',
                      onPressed: () => setState(() {
                        if (isLiked) {
                          _likedWorks.remove(workKey);
                        } else {
                          _likedWorks.add(workKey);
                        }
                      }),
                    ),
                    const SizedBox(width: 7),
                    _workActionButton(
                      icon: isSaved
                          ? Icons.bookmark_rounded
                          : Icons.bookmark_border_rounded,
                      color: isSaved ? const Color(0xFF365A9C) : _muted,
                      tooltip: isSaved ? 'Hapus simpanan' : 'Simpan karya',
                      onPressed: () => setState(() {
                        if (isSaved) {
                          _savedWorks.remove(workKey);
                        } else {
                          _savedWorks.add(workKey);
                        }
                      }),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _posterFallback(WorkDetailData work) {
    return ColoredBox(
      color: _pale,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(work.previewIcon, color: const Color(0xFF758199), size: 43),
          const SizedBox(height: 8),
          Text(
            work.previewLabel,
            style: const TextStyle(color: _muted, fontSize: 13),
          ),
        ],
      ),
    );
  }

  Widget _workActionButton({
    required IconData icon,
    required Color color,
    required String tooltip,
    required VoidCallback onPressed,
  }) {
    return SizedBox(
      width: 52,
      height: 48,
      child: IconButton(
        onPressed: onPressed,
        tooltip: tooltip,
        style: IconButton.styleFrom(
          backgroundColor: _pale,
          foregroundColor: color,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        icon: Icon(icon, size: 19),
      ),
    );
  }

  Widget _categoryChip(String label, {bool dark = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: dark ? _ink : _pale,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: dark ? Colors.white : _ink,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _tagChip(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: _pale,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: _ink,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
