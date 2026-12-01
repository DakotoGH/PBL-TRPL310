import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../shared/widgets/app_brand_header.dart';
import '../../../shared/widgets/app_bottom_navigation.dart';
import '../../../shared/widgets/quick_tag_strip.dart';
import '../../works/data/work_repository.dart';
import '../../works/models/work_detail_data.dart';
import '../../works/pages/work_detail_page.dart';

class ExplorePage extends StatefulWidget {
  final bool openSearch;
  final bool openFilters;
  final String? initialQuery;
  final String? initialTag;

  const ExplorePage({
    super.key,
    this.openSearch = false,
    this.openFilters = false,
    this.initialQuery,
    this.initialTag,
  });

  @override
  State<ExplorePage> createState() => _ExplorePageState();
}

class _ExplorePageState extends State<ExplorePage> {
  static const _ink = Color(0xFF17243A);
  static const _muted = Color(0xFF68768C);
  static const _page = Color(0xFFF7F8FC);
  static const _pale = Color(0xFFE8EFFF);

  final _search = TextEditingController();
  final _focus = FocusNode();
  final _repository = WorkRepository();
  final Set<String> _saved = {};
  final List<WorkDetailData> _works = [];
  StreamSubscription<User?>? _authSubscription;
  Timer? _refreshTimer;
  Timer? _searchDebounce;

  bool _isLoading = true;
  bool _isRefreshing = false;
  int _requestSequence = 0;
  String? _loadError;
  String? _historyUid;
  List<String> _recentTags = [];
  _ExploreFilters _filters = const _ExploreFilters();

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
    _search.text = widget.initialQuery ?? '';
    final initialTag = widget.initialTag?.trim();
    if (initialTag != null && initialTag.isNotEmpty) {
      _filters = _ExploreFilters(tags: {initialTag});
    }
    _loadWorks();
    _authSubscription = FirebaseAuth.instance.authStateChanges().listen(
      _loadRecentTagsForUser,
    );
    _refreshTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _loadWorks(),
    );
    if (widget.openSearch) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focus.requestFocus();
      });
    }
    if (initialTag != null && initialTag.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_recordRecentTags([initialTag]));
      });
    }
    if (widget.openFilters) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_openFilterDialog());
      });
    }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _searchDebounce?.cancel();
    _authSubscription?.cancel();
    _repository.dispose();
    _search.dispose();
    _focus.dispose();
    super.dispose();
  }

  String _workKey(WorkDetailData work) =>
      work.id.isEmpty ? work.title : work.id;

  int get _activeFilterCount =>
      (_filters.year == null ? 0 : 1) +
      (_filters.studyProgram == null ? 0 : 1) +
      _filters.tags.length;

  bool get _hasActiveSearchCriteria =>
      _search.text.trim().isNotEmpty || _activeFilterCount > 0;

  List<String> get _quickTags => _recentTags.isEmpty
      ? _recommendedTags
      : _recentTags.take(5).toList(growable: false);

  Future<void> _loadWorks({bool announce = false}) async {
    if (!mounted) return;
    final requestSequence = ++_requestSequence;
    setState(() {
      _isRefreshing = true;
      if (_works.isEmpty) _isLoading = true;
    });

    try {
      final works = await _repository.fetchApprovedWorks(
        query: _search.text,
        year: _filters.year,
        studyProgram: _filters.studyProgram,
        tags: _filters.tags.toList(),
      );
      if (!mounted || requestSequence != _requestSequence) return;
      setState(() {
        _works
          ..clear()
          ..addAll(works);
        _loadError = null;
      });
      if (announce) _message('Daftar karya berhasil diperbarui.');
    } catch (error) {
      if (!mounted || requestSequence != _requestSequence) return;
      setState(() => _loadError = error.toString());
      if (announce) _message('Karya belum bisa dimuat. Periksa server API.');
    } finally {
      if (mounted && requestSequence == _requestSequence) {
        setState(() {
          _isLoading = false;
          _isRefreshing = false;
        });
      }
    }
  }

  void _loadRecentTagsForUser(User? user) {
    final eligibleUser = user == null || user.isAnonymous ? null : user;
    final uid = eligibleUser?.uid;
    _historyUid = uid;
    if (mounted) setState(() => _recentTags = []);
    if (uid != null) unawaited(_fetchRecentTags(uid));
  }

  Future<void> _fetchRecentTags(String uid) async {
    try {
      final tags = await _repository.fetchRecentTags();
      if (!mounted || _historyUid != uid) return;
      setState(() => _recentTags = tags.take(5).toList(growable: false));
    } catch (_) {
      // Keep the five built-in suggestions available if history is offline.
    }
  }

  Future<void> _recordRecentTags(List<String> tags) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.isAnonymous || tags.isEmpty) return;
    _historyUid = user.uid;
    try {
      final recent = await _repository.recordRecentTags(tags);
      if (!mounted || _historyUid != user.uid) return;
      setState(() => _recentTags = recent.take(5).toList(growable: false));
    } catch (_) {
      if (mounted) {
        _message('Filter diterapkan, tetapi riwayat tag belum tersimpan.');
      }
    }
  }

  void _toggleQuickTag(String tag) {
    final tags = Set<String>.from(_filters.tags);
    final isAdding = tags.add(tag);
    if (!isAdding) tags.remove(tag);
    setState(() {
      _filters = _ExploreFilters(
        year: _filters.year,
        studyProgram: _filters.studyProgram,
        tags: tags,
      );
    });
    _loadWorks();
    if (isAdding) unawaited(_recordRecentTags([tag]));
  }

  void _scheduleSearch() {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(
      const Duration(milliseconds: 350),
      () => _loadWorks(),
    );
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

  Future<void> _openFilterDialog() async {
    final result = await showDialog<_ExploreFilters>(
      context: context,
      barrierColor: _ink.withValues(alpha: 0.42),
      builder: (_) => _ExploreFilterDialog(initialFilters: _filters),
    );

    if (!mounted || result == null) return;
    _searchDebounce?.cancel();
    setState(() {
      _filters = result.withoutResetFlag();
    });
    if (result.resetAll) _search.clear();
    await _loadWorks();
    if (!result.resetAll && result.tags.isNotEmpty) {
      await _recordRecentTags(result.tags.toList());
    }
  }

  Future<void> _openWorkDetail(WorkDetailData work) async {
    final result = await Navigator.push<WorkDetailResult>(
      context,
      MaterialPageRoute(
        builder: (_) => WorkDetailPage(
          work: work,
          isSaved: _saved.contains(_workKey(work)),
        ),
      ),
    );
    if (!mounted || result == null) return;
    setState(() {
      if (result.isSaved) {
        _saved.add(_workKey(work));
      } else {
        _saved.remove(_workKey(work));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final filterButtonLabel = _activeFilterCount == 0
        ? 'Filter karya'
        : 'Filter karya, $_activeFilterCount aktif';

    return Scaffold(
      backgroundColor: _page,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: RefreshIndicator(
                onRefresh: () => _loadWorks(announce: true),
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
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
                            'Jelajahi',
                            style: TextStyle(
                              color: _ink,
                              fontSize: 26,
                              height: 1.15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 5),
                          const Text(
                            'Temukan inovasi dan karya teknologi mahasiswa',
                            style: TextStyle(color: _muted, fontSize: 14),
                          ),
                          const SizedBox(height: 14),
                          _searchBar(filterButtonLabel),
                          const SizedBox(height: 8),
                          _quickTagChips(),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  'Daftar Karya',
                                  style: TextStyle(
                                    color: _ink,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              if (_isRefreshing && _works.isNotEmpty)
                                const SizedBox.square(
                                  dimension: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          _worksFeed(),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const AppBottomNavigation(selectedIndex: 1),
          ],
        ),
      ),
    );
  }

  Widget _topBar() {
    return AppBrandHeader(
      sectionLabel: 'Virtual Expo',
      onProfileTap: () => Navigator.pushNamed(context, '/profile'),
    );
  }

  Widget _searchBar(String filterButtonLabel) {
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: _search,
            focusNode: _focus,
            onChanged: (_) {
              setState(() {});
              _scheduleSearch();
            },
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _loadWorks(),
            style: const TextStyle(color: _ink, fontSize: 14),
            decoration: InputDecoration(
              hintText: 'Cari judul, tag, atau teknologi...',
              hintStyle: const TextStyle(color: _muted, fontSize: 14),
              prefixIcon: const Icon(Icons.search_rounded, size: 21),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Hapus pencarian',
                      onPressed: () {
                        _search.clear();
                        setState(() {});
                        _loadWorks();
                      },
                      icon: const Icon(Icons.close_rounded, size: 20),
                    ),
              filled: true,
              fillColor: Colors.white,
              contentPadding: const EdgeInsets.symmetric(vertical: 14),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(13),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 50,
          height: 50,
          child: IconButton(
            tooltip: filterButtonLabel,
            onPressed: _openFilterDialog,
            style: IconButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: _ink,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(13),
                side: const BorderSide(color: Color(0xFFE8EBF2)),
              ),
            ),
            icon: Stack(
              clipBehavior: Clip.none,
              children: [
                const Icon(Icons.tune_rounded, size: 22),
                if (_activeFilterCount > 0)
                  Positioned(
                    right: -8,
                    top: -8,
                    child: Container(
                      width: 17,
                      height: 17,
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(
                        color: Color(0xFFFFC928),
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        '$_activeFilterCount',
                        style: const TextStyle(
                          color: _ink,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _quickTagChips() {
    return QuickTagStrip(
      heading: _recentTags.isEmpty ? 'Rekomendasi tag' : 'Tag terakhir dicari',
      tags: _quickTags,
      selectedTags: _filters.tags,
      onTagTap: _toggleQuickTag,
    );
  }

  Widget _worksFeed() {
    if (_isLoading && _works.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 48),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_works.isEmpty) {
      return _emptyState(
        icon: _loadError == null
            ? Icons.inbox_outlined
            : Icons.cloud_off_outlined,
        title: _loadError == null
            ? _hasActiveSearchCriteria
                  ? 'Karya tidak ditemukan'
                  : 'Belum ada karya yang disetujui'
            : 'Karya belum bisa dimuat',
        message:
            _loadError ??
            (_hasActiveSearchCriteria
                ? 'Coba ubah kata pencarian atau kurangi filter yang dipilih.'
                : 'Karya yang disetujui akan tampil di sini.'),
        showRetry: _loadError != null,
      );
    }

    return Column(
      children: [
        for (var index = 0; index < _works.length; index++) ...[
          _ExploreWorkCard(
            work: _works[index],
            saved: _saved.contains(_workKey(_works[index])),
            onDetail: () => _openWorkDetail(_works[index]),
            onSave: () {
              final key = _workKey(_works[index]);
              setState(() {
                if (!_saved.add(key)) _saved.remove(key);
              });
              _message(
                _saved.contains(key)
                    ? 'Karya disimpan.'
                    : 'Karya dihapus dari simpanan.',
              );
            },
          ),
          if (index != _works.length - 1) const SizedBox(height: 12),
        ],
      ],
    );
  }

  Widget _emptyState({
    required IconData icon,
    required String title,
    required String message,
    bool showRetry = false,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 30),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
      ),
      child: Column(
        children: [
          Icon(icon, color: _muted, size: 34),
          const SizedBox(height: 10),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _ink,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: _muted, fontSize: 14, height: 1.4),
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
}

class _ExploreFilters {
  final int? year;
  final String? studyProgram;
  final Set<String> tags;
  final bool resetAll;

  const _ExploreFilters({
    this.year,
    this.studyProgram,
    this.tags = const {},
    this.resetAll = false,
  });

  _ExploreFilters withoutResetFlag() => _ExploreFilters(
    year: year,
    studyProgram: studyProgram,
    tags: Set<String>.from(tags),
  );
}

class _ExploreFilterDialog extends StatefulWidget {
  final _ExploreFilters initialFilters;

  const _ExploreFilterDialog({required this.initialFilters});

  @override
  State<_ExploreFilterDialog> createState() => _ExploreFilterDialogState();
}

class _ExploreFilterDialogState extends State<_ExploreFilterDialog> {
  static const _ink = Color(0xFF17243A);
  static const _muted = Color(0xFF68768C);
  static const _pale = Color(0xFFE8EFFF);
  static const _line = Color(0xFFE1E7F0);

  static const _programs = [
    'Teknologi Rekayasa Perangkat Lunak',
    'Teknik Informatika',
    'Teknologi Rekayasa Multimedia',
    'Rekayasa Keamanan Siber',
    'Animasi',
    'Teknologi Permainan',
    'Teknologi Geomatika',
  ];

  static const _allTags = [
    'Aplikasi Web',
    'Aplikasi Mobile',
    'Sistem Skala Industri',
    'Kecerdasan Buatan',
    'Rekayasa Data',
    'Komputasi Awan',
    'Flutter',
    'Laravel',
    'Aplikasi Praktis',
    'Basis Data',
    'Pemrograman Web',
    'Jaringan Komputer',
    'Sistem Informasi',
    'Administrasi Server',
    'PHP',
    'MySQL',
    'Desain Antarmuka',
    'Desain Grafis',
    'Produksi Video',
    'Produksi Audio',
    'Media Interaktif',
    'Identitas Merek',
    'Figma',
    'Keamanan Jaringan',
    'Keamanan Aplikasi',
    'Forensik Digital',
    'Pengujian Keamanan',
    'Kriptografi',
    'Deteksi Serangan Siber',
    'Animasi 2D',
    'Animasi 3D',
    'Pemodelan 3D',
    'Desain Karakter',
    'Efek Visual',
    'Grafis Gerak',
    'Blender',
    'Pembuatan Game',
    'Game 2D',
    'Game 3D',
    'Realitas Virtual',
    'Realitas Tertambah',
    'Desain Mekanik Game',
    'Unity',
    'Pemetaan Digital',
    'Sistem Informasi Geografis',
    'Penginderaan Jauh',
    'Survei Wilayah',
    'Pemetaan 3D',
    'Fotogrametri',
  ];

  late int? _year;
  late String? _studyProgram;
  late Set<String> _tags;
  bool _resetAll = false;

  @override
  void initState() {
    super.initState();
    _year = widget.initialFilters.year;
    _studyProgram = widget.initialFilters.studyProgram;
    _tags = Set<String>.from(widget.initialFilters.tags);
  }

  int get _selectedCount =>
      (_year == null ? 0 : 1) + (_studyProgram == null ? 0 : 1) + _tags.length;

  void _reset() {
    setState(() {
      _year = null;
      _studyProgram = null;
      _tags.clear();
      _resetAll = true;
    });
  }

  void _apply() {
    Navigator.pop(
      context,
      _ExploreFilters(
        year: _year,
        studyProgram: _studyProgram,
        tags: Set<String>.from(_tags),
        resetAll: _resetAll,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.of(context).size.height * 0.88;

    return Dialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 460, maxHeight: maxHeight),
        child: Column(
          children: [
            _header(),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _yearSection(),
                    const SizedBox(height: 18),
                    _programSection(),
                    const SizedBox(height: 18),
                    _tagSection(),
                  ],
                ),
              ),
            ),
            _footer(),
          ],
        ),
      ),
    );
  }

  Widget _header() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 13, 12, 11),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFFEEF1F5))),
      ),
      child: Column(
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Filter Karya',
                  style: TextStyle(
                    color: _ink,
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Tutup filter',
                visualDensity: VisualDensity.compact,
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded, color: _muted),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: Text(
                  '$_selectedCount kriteria dipilih',
                  style: const TextStyle(color: _muted, fontSize: 12),
                ),
              ),
              TextButton(
                onPressed: _reset,
                style: TextButton.styleFrom(
                  foregroundColor: _ink,
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                child: const Text(
                  'Reset',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _yearSection() {
    final options = <(String, int?)>[
      ('Semua Tahun', null),
      ('2025', 2025),
      ('2026', 2026),
    ];

    return _section(
      title: 'TAHUN RILIS PROYEK',
      child: Wrap(
        spacing: 7,
        runSpacing: 7,
        children: options.map((option) {
          final selected = _year == option.$2;
          return _choiceChip(
            label: option.$1,
            selected: selected,
            onSelected: () => setState(() => _year = option.$2),
          );
        }).toList(),
      ),
    );
  }

  Widget _programSection() {
    return _section(
      title: 'PROGRAM STUDI',
      trailing: 'Opsional',
      child: Column(
        children: _programs.map((program) {
          final selected = _studyProgram == program;
          return Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Material(
              color: selected ? _pale : Colors.white,
              borderRadius: BorderRadius.circular(11),
              child: InkWell(
                borderRadius: BorderRadius.circular(11),
                onTap: () => setState(() {
                  _studyProgram = selected ? null : program;
                }),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 46),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(color: selected ? _ink : _line),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          program,
                          style: TextStyle(
                            color: _ink,
                            fontSize: 14,
                            height: 1.2,
                            fontWeight: selected
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(
                        selected
                            ? Icons.radio_button_checked_rounded
                            : Icons.radio_button_unchecked_rounded,
                        color: selected ? _ink : const Color(0xFFCAD3E0),
                        size: 21,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _tagSection() {
    return _section(
      title: 'TAG',
      trailing: _tags.isEmpty ? 'Opsional' : '${_tags.length} dipilih',
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: _allTags.map((tag) {
          final selected = _tags.contains(tag);
          return _choiceChip(
            label: tag,
            selected: selected,
            onSelected: () => setState(() {
              if (selected) {
                _tags.remove(tag);
              } else {
                _tags.add(tag);
              }
            }),
          );
        }).toList(),
      ),
    );
  }

  Widget _section({
    required String title,
    required Widget child,
    String? trailing,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  color: _muted,
                  fontSize: 12,
                  letterSpacing: 0.3,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            if (trailing != null)
              Text(
                trailing,
                style: const TextStyle(color: _muted, fontSize: 12),
              ),
          ],
        ),
        const SizedBox(height: 9),
        child,
      ],
    );
  }

  Widget _choiceChip({
    required String label,
    required bool selected,
    required VoidCallback onSelected,
  }) {
    return Material(
      color: selected ? _pale : Colors.white,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onSelected,
        child: Container(
          constraints: const BoxConstraints(minHeight: 40),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: selected ? _ink : _line),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? _ink : const Color(0xFF46566F),
              fontSize: 13,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }

  Widget _footer() {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFEEF1F5))),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 1,
            child: SizedBox(
              height: 46,
              child: OutlinedButton(
                onPressed: _reset,
                style: OutlinedButton.styleFrom(
                  foregroundColor: _ink,
                  side: const BorderSide(color: Color(0xFFCCD5E2)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: const Text('Atur Ulang'),
              ),
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            flex: 2,
            child: SizedBox(
              height: 46,
              child: ElevatedButton(
                onPressed: _apply,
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
                child: const Text('Terapkan'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ExploreWorkCard extends StatelessWidget {
  final WorkDetailData work;
  final bool saved;
  final VoidCallback onDetail;
  final VoidCallback onSave;

  const _ExploreWorkCard({
    required this.work,
    required this.saved,
    required this.onDetail,
    required this.onSave,
  });

  static const _ink = Color(0xFF17243A);
  static const _muted = Color(0xFF68768C);
  static const _pale = Color(0xFFE8EFFF);

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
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
                  _posterFallback()
                else
                  Image.network(
                    work.posterUrl!,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => _posterFallback(),
                  ),
                Positioned(top: 11, left: 11, child: _categoryChip()),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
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
                        color: _muted,
                        size: 16,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${work.viewCount} dilihat',
                        style: const TextStyle(color: _muted, fontSize: 12),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  work.title,
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 18,
                    height: 1.25,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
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
                if (work.tags.isNotEmpty) ...[
                  const SizedBox(height: 9),
                  Wrap(
                    spacing: 6,
                    runSpacing: 5,
                    children: [
                      ...work.tags.take(4).map(_tagChip),
                      if (work.tags.length > 4)
                        _tagChip('+${work.tags.length - 4}'),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 46,
                        child: ElevatedButton.icon(
                          onPressed: onDetail,
                          iconAlignment: IconAlignment.end,
                          icon: const Icon(
                            Icons.arrow_forward_rounded,
                            size: 18,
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
                    SizedBox(
                      width: 50,
                      height: 46,
                      child: IconButton(
                        onPressed: onSave,
                        tooltip: saved ? 'Hapus simpanan' : 'Simpan karya',
                        style: IconButton.styleFrom(
                          backgroundColor: const Color(0xFFF3F6FF),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: const BorderSide(color: Color(0xFFE4E9F2)),
                          ),
                        ),
                        icon: Icon(
                          saved
                              ? Icons.bookmark_rounded
                              : Icons.bookmark_border_rounded,
                          size: 20,
                          color: saved ? _ink : _muted,
                        ),
                      ),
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

  Widget _posterFallback() {
    return ColoredBox(
      color: _pale,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.9),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(
              work.previewIcon,
              color: const Color(0xFF758199),
              size: 25,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            work.previewLabel,
            style: const TextStyle(color: _muted, fontSize: 13),
          ),
        ],
      ),
    );
  }

  Widget _categoryChip() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFFE1EAFF),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        work.category,
        style: const TextStyle(
          color: Color(0xFF466AA8),
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _tagChip(String tag) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: _pale,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Text(
        tag,
        style: const TextStyle(
          color: _ink,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
