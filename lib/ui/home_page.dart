import 'dart:math';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import '../models/post.dart';
import '../services/api.dart';
import '../services/follow_store.dart';
import '../services/post_filter.dart';
import '../services/settings_store.dart';
import '../services/update_checker.dart';
import 'filter_page.dart';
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
  late final TextEditingController _proxyController;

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
  SankakuApiException? _apiError;

  String _searchTags = '';
  PostFilter _filter = const PostFilter();
  String? _followingFilter; // null = semua tag yang diikuti

  /// Seed pengacakan untuk urutan 'acak': hanya berubah saat filter
  /// diterapkan / feed dimuat ulang, supaya urutan tidak berubah
  /// sendiri di setiap rebuild.
  int _randomSeed = 0;

  int get _columns => widget.settings.gridColumns;
  String get _ratingFilter => widget.settings.ratingFilter;

  @override
  void initState() {
    super.initState();
    _filter = widget.settings.postFilter;
    _proxyController =
        TextEditingController(text: widget.settings.proxyUrl);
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
    _proxyController.dispose();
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
    return applyPostFilter(
      posts,
      _filter,
      ratingFilter: _ratingFilter,
      random: Random(_randomSeed),
    );
  }

  /// Tag pencarian efektif untuk API: tag dari kolom cari +
  /// `fav:<username>` dari Filter (server-side), dipisah spasi.
  String get _effectiveTags {
    final parts = <String>[];
    if (_searchTags.trim().isNotEmpty) parts.add(_searchTags.trim());
    final extra = _filter.extraApiTags;
    if (extra.isNotEmpty) parts.add(extra);
    return parts.join(' ');
  }

  void _setError(Object e) {
    if (e is SankakuApiException) {
      _error = e.message;
      _apiError = e;
    } else {
      _error = e.toString();
      _apiError = null;
    }
  }

  Future<void> _loadForYou({bool refresh = false}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
      _apiError = null;
      if (refresh) {
        _forYouPage = 1;
        _forYouHasMore = true;
        _randomSeed = DateTime.now().millisecondsSinceEpoch;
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
      if (mounted) setState(() => _setError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadExplore({bool refresh = false}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
      _apiError = null;
      if (refresh) {
        _explorePage = 1;
        _exploreHasMore = true;
        _randomSeed = DateTime.now().millisecondsSinceEpoch;
      }
    });
    try {
      final posts = await widget.api.fetchPosts(
        tags: _effectiveTags,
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
      if (mounted) setState(() => _setError(e));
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
      _apiError = null;
    });
    try {
      final posts = await widget.api.fetchFollowing(_followedTags);
      if (mounted) setState(() => _followingPosts = posts);
    } catch (e) {
      if (mounted) setState(() => _setError(e));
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

  /// Buka panel Filter. Hasilnya (filter baru + rating baru) disimpan
  /// lalu feed dimuat ulang dengan filter itu.
  Future<void> _openFilter() async {
    final result = await Navigator.of(context).push<(PostFilter, String)>(
      MaterialPageRoute(
        builder: (context) => FilterPage(
          initialFilter: _filter,
          initialRating: _ratingFilter,
        ),
      ),
    );
    if (result == null || !mounted) return;
    final (newFilter, newRating) = result;
    await widget.settings.setPostFilter(newFilter);
    await widget.settings.setRatingFilter(newRating);
    setState(() {
      _filter = newFilter;
      _randomSeed = DateTime.now().millisecondsSinceEpoch;
    });
    if (_tabController.index == 1) {
      _loadExplore(refresh: true);
    } else {
      setState(() {});
    }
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
            icon: Icon(
              Icons.tune,
              color: _filter.isDefault ? Colors.white : Colors.yellow,
            ),
            tooltip: 'Filter',
            onPressed: _openFilter,
          ),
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
              'date': 'Terbaru',
              'score': 'Skor tertinggi',
            }.entries)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: ChoiceChip(
                  label: Text(entry.value),
                  selected: _filter.orderBy == entry.key,
                  onSelected: (_) async {
                    final next = _filter.copyWith(orderBy: entry.key);
                    await widget.settings.setPostFilter(next);
                    setState(() {
                      _filter = next;
                      _randomSeed =
                          DateTime.now().millisecondsSinceEpoch;
                    });
                  },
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
      final apiError = _apiError;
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
              // Kasus HP Fiz: DNS gagal (Failed host lookup) walau VPN
              // nyala. Jelaskan apa yang dicoba + apa yang bisa dilakukan,
              // bukan sekadar "coba lagi".
              if (apiError != null && apiError.isDnsFailure) ...[
                const SizedBox(height: 8),
                const Text(
                  'DNS sankakuapi.com tidak bisa di-resolve di HP ini '
                  '(kemungkinan diblokir ISP). Coba: nyalakan VPN, lalu '
                  'isi URL Proxy Cloudflare Worker di menu drawer → '
                  'URL Proxy (lihat README cara deploy-nya).',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white54, fontSize: 12),
                ),
              ],
              if (apiError != null && apiError.triedHosts.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  'Sudah dicoba: ${apiError.triedHosts.join(', ')}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: Colors.white38, fontSize: 11),
                ),
              ],
              if (apiError != null && apiError.detail.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  apiError.detail,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: Colors.white38, fontSize: 11),
                ),
              ],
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
            mediaUrl: widget.api.mediaUrl,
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
          mediaUrl: widget.api.mediaUrl,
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
      builder: (context) =>
          _VideoPeekDialog(post: post, mediaUrl: widget.api.mediaUrl),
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
          Padding(
            padding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'URL Proxy (opsional)',
                  style: TextStyle(color: Colors.white),
                ),
                const Text(
                  'URL Cloudflare Worker (lihat proxy/worker.js). '
                  'Dipakai sebagai fallback kalau host API langsung '
                  'tidak bisa di-resolve (kasus DNS ke-blok di HP). '
                  'Kosongkan untuk tidak memakai proxy.',
                  style: TextStyle(color: Colors.white54, fontSize: 12),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _proxyController,
                        style: const TextStyle(
                            color: Colors.white, fontSize: 13),
                        decoration: const InputDecoration(
                          hintText:
                              'https://sankaku-proxy.NAMA.workers.dev',
                          hintStyle: TextStyle(
                              color: Colors.white38, fontSize: 12),
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: () async {
                        await widget.settings
                            .setProxyUrl(_proxyController.text);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('URL Proxy disimpan.'),
                            ),
                          );
                        }
                        // Proxy berubah: muat ulang feed tab aktif.
                        if (_tabController.index == 0) {
                          _loadForYou(refresh: true);
                        } else if (_tabController.index == 1) {
                          _loadExplore(refresh: true);
                        } else {
                          _loadFollowing();
                        }
                      },
                      child: const Text('Simpan'),
                    ),
                  ],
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
  const _VideoPeekDialog({required this.post, required this.mediaUrl});
  final SankakuPost post;

  /// Pemeta URL media (lewat proxy kalau proxy diisi).
  final String Function(String) mediaUrl;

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
    final rawUrl = widget.post.sampleUrl.isNotEmpty
        ? widget.post.sampleUrl
        : widget.post.fileUrl;
    final url = widget.mediaUrl(rawUrl);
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
