import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import '../models/post.dart';
import '../services/api.dart';
import '../services/follow_store.dart';
import '../services/settings_store.dart';
import '../services/update_checker.dart';
import 'post_card.dart';
import 'viewer_page.dart';

/// Halaman utama — tampilan Browse meniru APK ori:
/// header oranye, background gelap, kolom cari "Enter tags...",
/// Trending tags di atas, tab Untuk Kamu / Jelajahi / Mengikuti,
/// grid preview (default 2 kolom).
///
/// TIDAK ADA fitur AI Companion, Plus, atau Premium di aplikasi ini.
/// Login juga tidak ada di v0.1.0 (ditunda) — tab Mengikuti memakai
/// daftar tag lokal (lihat FollowStore).
class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.api,
    required this.followStore,
    required this.settings,
  });

  final SankakuApi api;
  final FollowStore followStore;
  final AppSettings settings;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _followController = TextEditingController();

  List<SankakuPost> _forYouPosts = [];
  List<SankakuPost> _explorePosts = [];
  List<SankakuPost> _followingPosts = [];
  List<String> _followedTags = [];

  int _forYouPage = 1;
  int _explorePage = 1;
  bool _loading = false;
  bool _forYouHasMore = true;
  bool _exploreHasMore = true;
  String? _error;

  String _searchTags = '';
  String _sort = 'terbaru'; // 'terbaru' atau 'skor'
  String? _followingFilter; // null = semua tag yang diikuti

  int get _columns => widget.settings.gridColumns;
  String get _ratingFilter => widget.settings.ratingFilter;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(_onTabChanged);
    _scrollController.addListener(_onScroll);
    _loadForYou(refresh: true);
    _loadFollowed();
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    _scrollController.dispose();
    _searchController.dispose();
    _followController.dispose();
    super.dispose();
  }

  void _onTabChanged() {
    if (!_tabController.indexIsChanging) {
      setState(() {});
      if (_tabController.index == 2) _loadFollowing();
    }
  }

  void _onScroll() {
    if (_loading) return;
    if (_scrollController.position.pixels <
        _scrollController.position.maxScrollExtent - 400) {
      return;
    }
    if (_tabController.index == 0 && _forYouHasMore) {
      _loadForYou();
    } else if (_tabController.index == 1 && _exploreHasMore) {
      _loadExplore();
    }
  }

  List<SankakuPost> _visible(List<SankakuPost> posts) {
    var list = posts.where((p) => postMatchesRating(p, _ratingFilter)).toList();
    if (_sort == 'skor') {
      list.sort((a, b) => b.totalScore.compareTo(a.totalScore));
    }
    return list;
  }

  Future<void> _loadForYou({bool refresh = false}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
      if (refresh) {
        _forYouPage = 1;
        _forYouHasMore = true;
      }
    });
    try {
      final posts = await widget.api.fetchPosts(page: _forYouPage);
      if (!mounted) return;
      setState(() {
        if (refresh) {
          _forYouPosts = posts;
        } else {
          _forYouPosts = [..._forYouPosts, ...posts];
        }
        if (posts.length < SankakuApi.pageSize) _forYouHasMore = false;
        _forYouPage++;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadExplore({bool refresh = false}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
      if (refresh) {
        _explorePage = 1;
        _exploreHasMore = true;
      }
    });
    try {
      final posts = await widget.api.fetchPosts(
        tags: _searchTags,
        page: _explorePage,
      );
      if (!mounted) return;
      setState(() {
        if (refresh) {
          _explorePosts = posts;
        } else {
          _explorePosts = [..._explorePosts, ...posts];
        }
        if (posts.length < SankakuApi.pageSize) _exploreHasMore = false;
        _explorePage++;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadFollowed() async {
    final tags = await widget.followStore.load();
    if (mounted) setState(() => _followedTags = tags);
  }

  Future<void> _loadFollowing() async {
    if (_followedTags.isEmpty) {
      setState(() => _followingPosts = []);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final posts = await widget.api.fetchFollowing(_followedTags);
      if (mounted) setState(() => _followingPosts = posts);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _search(String tags) {
    final clean = tags.trim();
    setState(() => _searchTags = clean);
    _tabController.animateTo(1);
    _loadExplore(refresh: true);
  }

  Future<void> _followTag(String tag) async {
    await widget.followStore.follow(tag);
    await _loadFollowed();
    await _loadFollowing();
  }

  Future<void> _unfollowTag(String tag) async {
    await widget.followStore.unfollow(tag);
    if (_followingFilter == normalizeTag(tag)) {
      setState(() => _followingFilter = null);
    }
    await _loadFollowed();
    await _loadFollowing();
  }

  List<SankakuPost> get _currentPosts {
    switch (_tabController.index) {
      case 0:
        return _visible(_forYouPosts);
      case 1:
        return _visible(_explorePosts);
      case 2:
        final base = _followingFilter == null
            ? _followingPosts
            : _followingPosts
                .where((p) => p.tags
                    .any((t) => t.name == _followingFilter))
                .toList();
        return _visible(base);
      default:
        return const [];
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF303030),
      appBar: AppBar(
        backgroundColor: const Color(0xFFFF8C00),
        title: const Text('Browse'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Muat ulang',
            onPressed: () {
              if (_tabController.index == 0) {
                _loadForYou(refresh: true);
              } else if (_tabController.index == 1) {
                _loadExplore(refresh: true);
              } else {
                _loadFollowing();
              }
            },
          ),
        ],
      ),
      drawer: _buildDrawer(context),
      body: Column(
        children: [
          _buildSearchBar(),
          _buildTrendingTags(),
          _buildTabs(),
          _buildFilters(),
          if (_tabController.index == 2) _buildFollowingBar(),
          Expanded(child: _buildGrid()),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(12),
              child: CircularProgressIndicator(color: Colors.orange),
            ),
        ],
      ),
    );
  }

  Widget _buildSearchBar() {
    return Container(
      color: const Color(0xFFCC6600),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Row(
        children: [
          const Icon(Icons.search, color: Colors.white),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _searchController,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                hintText: 'Enter tags...',
                hintStyle: TextStyle(color: Colors.white70),
                border: InputBorder.none,
              ),
              textInputAction: TextInputAction.search,
              onSubmitted: _search,
            ),
          ),
          if (_searchTags.isNotEmpty)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Chip(
                  label: Text(_searchTags),
                  deleteIcon: const Icon(Icons.close, size: 16),
                  onDeleted: () {
                    _searchController.clear();
                    _search('');
                  },
                ),
                IconButton(
                  icon: Icon(
                    _followedTags.contains(normalizeTag(_searchTags))
                        ? Icons.check_circle
                        : Icons.add_circle_outline,
                    color: Colors.white,
                  ),
                  tooltip: 'Ikuti tag ini',
                  onPressed: () => _followTag(_searchTags),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildTrendingTags() {
    return Container(
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Trending tags',
            style: TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 36,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: kTrendingTags.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, i) {
                final tag = kTrendingTags[i];
                return ActionChip(
                  label: Text(tag.replaceAll('_', ' ')),
                  backgroundColor: Colors.purple[800],
                  labelStyle: const TextStyle(color: Colors.white),
                  onPressed: () {
                    _searchController.text = tag;
                    _search(tag);
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabs() {
    return TabBar(
      controller: _tabController,
      indicatorColor: Colors.orange,
      labelColor: Colors.white,
      unselectedLabelColor: Colors.white54,
      tabs: const [
        Tab(text: 'Untuk Kamu'),
        Tab(text: 'Jelajahi'),
        Tab(text: 'Mengikuti'),
      ],
    );
  }

  Widget _buildFilters() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            const Text('Rating: ',
                style: TextStyle(color: Colors.white70, fontSize: 12)),
            for (final f in kRatingFilters)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: ChoiceChip(
                  label: Text(ratingFilterLabel(f)),
                  selected: _ratingFilter == f,
                  onSelected: (_) async {
                    await widget.settings.setRatingFilter(f);
                    setState(() {});
                  },
                ),
              ),
            const SizedBox(width: 12),
            const Text('Urut: ',
                style: TextStyle(color: Colors.white70, fontSize: 12)),
            for (final entry in {
              'terbaru': 'Terbaru',
              'skor': 'Skor tertinggi',
            }.entries)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: ChoiceChip(
                  label: Text(entry.value),
                  selected: _sort == entry.key,
                  onSelected: (_) => setState(() => _sort = entry.key),
                ),
              ),
            const SizedBox(width: 12),
            const Text('Kolom: ',
                style: TextStyle(color: Colors.white70, fontSize: 12)),
            for (var c = 2; c <= 6; c++)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: ChoiceChip(
                  label: Text('$c'),
                  selected: _columns == c,
                  onSelected: (_) async {
                    await widget.settings.setGridColumns(c);
                    setState(() {});
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildFollowingBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _followController,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                    hintText: 'Ikuti tag... (mis. blue_archive)',
                    hintStyle: TextStyle(color: Colors.white54),
                    border: InputBorder.none,
                  ),
                  textInputAction: TextInputAction.done,
                  onSubmitted: (v) async {
                    if (v.trim().isEmpty) return;
                    await _followTag(v);
                    _followController.clear();
                  },
                ),
              ),
              TextButton(
                onPressed: () async {
                  final v = _followController.text;
                  if (v.trim().isEmpty) return;
                  await _followTag(v);
                  _followController.clear();
                },
                child: const Text('Ikuti',
                    style: TextStyle(color: Colors.orange)),
              ),
            ],
          ),
          if (_followedTags.isEmpty)
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Belum ada tag yang diikuti. Ikuti tag dari kolom di atas '
                'atau dari tombol + di post.',
                style: TextStyle(color: Colors.white54, fontSize: 12),
              ),
            )
          else
            Align(
              alignment: Alignment.centerLeft,
              child: Wrap(
                spacing: 4,
                children: [
                  ChoiceChip(
                    label: const Text('Semua'),
                    selected: _followingFilter == null,
                    onSelected: (_) =>
                        setState(() => _followingFilter = null),
                  ),
                  for (final tag in _followedTags)
                    InputChip(
                      label: Text(tag),
                      selected: _followingFilter == tag,
                      onSelected: (_) => setState(
                          () => _followingFilter = tag),
                      onDeleted: () => _unfollowTag(tag),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildGrid() {
    final posts = _currentPosts;
    if (_error != null && posts.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off, color: Colors.white54, size: 48),
              const SizedBox(height: 12),
              Text(
                'Gagal memuat: $_error',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70),
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: () {
                  if (_tabController.index == 0) {
                    _loadForYou(refresh: true);
                  } else if (_tabController.index == 1) {
                    _loadExplore(refresh: true);
                  } else {
                    _loadFollowing();
                  }
                },
                child: const Text('Coba lagi'),
              ),
            ],
          ),
        ),
      );
    }
    if (posts.isEmpty && !_loading) {
      return const Center(
        child: Text(
          'Belum ada post. Coba ganti tag atau filter.',
          style: TextStyle(color: Colors.white54),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: () async {
        if (_tabController.index == 0) {
          await _loadForYou(refresh: true);
        } else if (_tabController.index == 1) {
          await _loadExplore(refresh: true);
        } else {
          await _loadFollowing();
        }
      },
      child: GridView.builder(
        controller: _scrollController,
        padding: const EdgeInsets.all(4),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: _columns,
          crossAxisSpacing: 4,
          mainAxisSpacing: 4,
          childAspectRatio: 0.8,
        ),
        itemCount: posts.length,
        itemBuilder: (context, i) {
          final post = posts[i];
          return PostCard(
            post: post,
            onOpen: () => _openViewer(posts, i),
            onPeek: post.isVideo ? () => _showVideoPeek(post) : null,
          );
        },
      ),
    );
  }

  void _openViewer(List<SankakuPost> posts, int index) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => ViewerPage(
          posts: posts,
          initialIndex: index,
          followStore: widget.followStore,
          onTagSearch: (tag) {
            _searchController.text = tag;
            _search(tag);
          },
        ),
      ),
    );
  }

  /// Tekan lama video di grid: jendela preview diperbesar yang
  /// memutar potongan videonya (muted, loop), biar ketahuan isinya.
  void _showVideoPeek(SankakuPost post) {
    showDialog(
      context: context,
      builder: (context) => _VideoPeekDialog(post: post),
    );
  }

  Widget _buildDrawer(BuildContext context) {
    return Drawer(
      backgroundColor: const Color(0xFF303030),
      child: ListView(
        children: [
          const DrawerHeader(
            decoration: BoxDecoration(color: Color(0xFFFF8C00)),
            child: Text(
              'Sankaku Fiz\nv$kAppVersion',
              style: TextStyle(color: Colors.white, fontSize: 20),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.grid_view, color: Colors.white70),
            title: const Text('Kolom grid',
                style: TextStyle(color: Colors.white)),
            subtitle: Text('$_columns kolom (2–6)',
                style: const TextStyle(color: Colors.white54)),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.remove, color: Colors.white),
                  onPressed: () async {
                    await widget.settings
                        .setGridColumns(_columns - 1);
                    setState(() {});
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.add, color: Colors.white),
                  onPressed: () async {
                    await widget.settings
                        .setGridColumns(_columns + 1);
                    setState(() {});
                  },
                ),
              ],
            ),
          ),
          ListTile(
            leading:
                const Icon(Icons.system_update, color: Colors.white70),
            title: const Text('Cek Pembaruan',
                style: TextStyle(color: Colors.white)),
            subtitle: const Text('Cek version.json di GitHub',
                style: TextStyle(color: Colors.white54)),
            onTap: () {
              Navigator.of(context).pop();
              _checkUpdate(context);
            },
          ),
          const Divider(color: Colors.white24),
          const ListTile(
            title: Text(
              'Login Sankaku ditunda dulu. Tab Mengikuti untuk '
              'sekarang menyimpan tag di HP saja; nanti saat login '
              'ditambahkan, daftarnya ditarik dari akun.',
              style: TextStyle(color: Colors.white54, fontSize: 12),
            ),
          ),
          const ListTile(
            title: Text(
              'Versi ini dibuat dari nol, tanpa AI Companion, '
              'Plus, dan Premium.',
              style: TextStyle(color: Colors.white54, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _checkUpdate(BuildContext context) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const AlertDialog(
        content: Row(
          children: [
            CircularProgressIndicator(color: Colors.orange),
            SizedBox(width: 16),
            Text('Mengecek pembaruan...'),
          ],
        ),
      ),
    );
    final result = await UpdateChecker().check();
    if (!context.mounted) return;
    Navigator.of(context).pop();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          result.hasUpdate ? 'Pembaruan tersedia' : 'Cek Pembaruan',
        ),
        content: Text(
          result.message +
              (result.changelog != null ? '\n\n${result.changelog}' : ''),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Tutup'),
          ),
          if (result.hasUpdate && result.downloadUrl != null)
            TextButton(
              onPressed: () async {
                final uri = Uri.parse(result.downloadUrl!);
                await launchUrl(uri,
                    mode: LaunchMode.externalApplication);
              },
              child: const Text('Buka halaman unduhan'),
            ),
        ],
      ),
    );
  }
}

/// Jendela preview video diperbesar (tekan lama di grid).
/// Video diputar muted + loop. Controller dibuat di sini (saat dialog
/// dibuka) dan dibuang saat dialog ditutup — tidak ada preload.
class _VideoPeekDialog extends StatefulWidget {
  const _VideoPeekDialog({required this.post});
  final SankakuPost post;

  @override
  State<_VideoPeekDialog> createState() => _VideoPeekDialogState();
}

class _VideoPeekDialogState extends State<_VideoPeekDialog> {
  VideoPlayerController? _controller;
  bool _ready = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final url = widget.post.sampleUrl.isNotEmpty
        ? widget.post.sampleUrl
        : widget.post.fileUrl;
    final controller = VideoPlayerController.networkUrl(Uri.parse(url));
    _controller = controller;
    try {
      await controller.initialize();
      await controller.setVolume(0);
      await controller.setLooping(true);
      await controller.play();
      if (mounted) setState(() => _ready = true);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final duration = formatDuration(widget.post.durationSeconds);
    return Dialog(
      backgroundColor: Colors.black,
      insetPadding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AspectRatio(
            aspectRatio: _ready && _controller != null
                ? _controller!.value.aspectRatio
                : 16 / 9,
            child: _ready && _controller != null
                ? VideoPlayer(_controller!)
                : _error != null
                    ? const Center(
                        child: Text('Video tidak bisa diputar.',
                            style: TextStyle(color: Colors.white70)),
                      )
                    : const Center(
                        child: CircularProgressIndicator(
                            color: Colors.orange),
                      ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                const Icon(Icons.play_circle_fill, color: Colors.white70),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    duration != null
                        ? 'Preview video • $duration'
                        : 'Preview video',
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Tutup',
                      style: TextStyle(color: Colors.orange)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
