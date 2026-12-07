import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/post_filter.dart';
import '../services/settings_store.dart';

/// Panel Filter — meniru panel Filter APK ori (screenshot Fiz):
/// header oranye "Filter" dengan CLEAR / APPLY, baris-baris dropdown
/// gelap.
///
/// - Order By, Date, Threshold, Hide posts in books, Size, File Type,
///   Favorited by, Uploader: bisa diubah, diterapkan saat APPLY.
/// - Rating: memakai filter rating yang sama dengan chip di Browse
///   (disimpan di AppSettings), diubah di sini ikut mengubah chip.
/// - Recommended dan Voted by: BUTUH LOGIN / data server — tampil
///   tapi NONAKTIF dengan label "butuh login". Jangan dipalsukan.
///
/// Halaman ini mengembalikan [PostFilter] baru lewat Navigator.pop
/// saat APPLY ditekan, atau null kalau dibatalkan (tombol kembali).
/// CLEAR mengembalikan semua ke default dan langsung diterapkan
/// (pop dengan PostFilter default).
class FilterPage extends StatefulWidget {
  const FilterPage({
    super.key,
    required this.initialFilter,
    required this.initialRating,
  });

  final PostFilter initialFilter;

  /// Rating saat ini ("semua"/"s"/"q"/"e").
  final String initialRating;

  @override
  State<FilterPage> createState() => _FilterPageState();
}

class _FilterPageState extends State<FilterPage> {
  late PostFilter _filter;
  late String _rating;
  late final TextEditingController _thresholdController;
  late final TextEditingController _favoritedByController;
  late final TextEditingController _uploaderController;

  @override
  void initState() {
    super.initState();
    _filter = widget.initialFilter;
    _rating = widget.initialRating;
    _thresholdController = TextEditingController(
      text: _filter.threshold?.toString() ?? '',
    );
    _favoritedByController =
        TextEditingController(text: _filter.favoritedBy);
    _uploaderController = TextEditingController(text: _filter.uploader);
  }

  @override
  void dispose() {
    _thresholdController.dispose();
    _favoritedByController.dispose();
    _uploaderController.dispose();
    super.dispose();
  }

  int? _readThreshold() {
    final v = _thresholdController.text.trim();
    if (v.isEmpty) return null;
    final parsed = int.tryParse(v);
    if (parsed == null || parsed < 0) return null;
    return parsed;
  }

  PostFilter _currentFilter() => _filter.copyWith(
        threshold: _readThreshold(),
        clearThreshold: _readThreshold() == null,
        favoritedBy: _favoritedByController.text.trim(),
        uploader: _uploaderController.text.trim(),
      );

  void _apply() {
    Navigator.of(context).pop(
      (_currentFilter(), _rating),
    );
  }

  void _clear() {
    Navigator.of(context).pop((const PostFilter(), 's'));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF303030),
      appBar: AppBar(
        backgroundColor: const Color(0xFFFF8C00),
        title: const Text('Filter'),
        actions: [
          TextButton(
            onPressed: _clear,
            child: const Text('CLEAR',
                style: TextStyle(color: Colors.white)),
          ),
          TextButton(
            onPressed: _apply,
            child: const Text('APPLY',
                style: TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
      body: ListView(
        children: [
          _dropdownRow(
            label: 'Order By',
            value: _filter.orderBy,
            items: kOrderByValues,
            itemLabel: orderByLabel,
            onChanged: (v) => setState(
                () => _filter = _filter.copyWith(orderBy: v)),
          ),
          _dropdownRow(
            label: 'Date',
            value: _filter.dateRange,
            items: kDateRangeValues,
            itemLabel: dateRangeLabel,
            onChanged: (v) => setState(
                () => _filter = _filter.copyWith(dateRange: v)),
          ),
          _dropdownRow(
            label: 'Rating',
            value: _rating,
            items: kRatingFilters,
            itemLabel: ratingFilterLabel,
            onChanged: (v) => setState(() => _rating = v!),
          ),
          _textRow(
            label: 'Threshold',
            hint: 'Skor minimum, kosong = tanpa batas',
            controller: _thresholdController,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          ),
          SwitchListTile(
            title: const Text('Hide posts in books',
                style: TextStyle(color: Colors.white)),
            subtitle: const Text(
              'Sembunyikan post yang masuk pool/buku',
              style: TextStyle(color: Colors.white54, fontSize: 12),
            ),
            value: _filter.hideInBooks,
            activeThumbColor: Colors.orange,
            onChanged: (v) => setState(
                () => _filter = _filter.copyWith(hideInBooks: v)),
          ),
          _dropdownRow(
            label: 'Size',
            value: _filter.size,
            items: kSizeValues,
            itemLabel: sizeLabel,
            onChanged: (v) =>
                setState(() => _filter = _filter.copyWith(size: v)),
          ),
          _dropdownRow(
            label: 'File Type',
            value: _filter.fileType,
            items: kFileTypeValues,
            itemLabel: fileTypeLabel,
            onChanged: (v) => setState(
                () => _filter = _filter.copyWith(fileType: v)),
          ),
          _textRow(
            label: 'Favorited by',
            hint: 'Username (dikirim sebagai fav:username)',
            controller: _favoritedByController,
          ),
          const ListTile(
            title: Text('Recommended',
                style: TextStyle(color: Colors.white38)),
            trailing: Text('-',
                style: TextStyle(color: Colors.white38, fontSize: 18)),
            subtitle: Text('Butuh login — belum tersedia',
                style: TextStyle(color: Colors.white38, fontSize: 12)),
            enabled: false,
          ),
          _textRow(
            label: 'Uploader',
            hint: 'Username pengunggah',
            controller: _uploaderController,
          ),
          const ListTile(
            title: Text('Voted by',
                style: TextStyle(color: Colors.white38)),
            trailing: Text('-',
                style: TextStyle(color: Colors.white38, fontSize: 18)),
            subtitle: Text('Butuh login — belum tersedia',
                style: TextStyle(color: Colors.white38, fontSize: 12)),
            enabled: false,
          ),
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'Catatan: Order By, Date, Threshold, Hide in books, '
              'Size, File Type, dan Uploader disaring dari post yang '
              'sudah dimuat. Favorited by dikirim ke server sebagai '
              'tag fav:username (akun privat akan gagal dimuat).',
              style: TextStyle(color: Colors.white54, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _dropdownRow({
    required String label,
    required String value,
    required List<String> items,
    required String Function(String) itemLabel,
    required void Function(String?) onChanged,
  }) {
    return Container(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Colors.white12)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(label,
                style: const TextStyle(color: Colors.white, fontSize: 16)),
          ),
          DropdownButton<String>(
            value: value,
            dropdownColor: const Color(0xFF404040),
            style: const TextStyle(color: Colors.white, fontSize: 16),
            underline: const SizedBox.shrink(),
            icon: const Icon(Icons.keyboard_arrow_down, color: Colors.white),
            items: [
              for (final item in items)
                DropdownMenuItem<String>(
                  value: item,
                  child: Text(itemLabel(item)),
                ),
            ],
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }

  Widget _textRow({
    required String label,
    required String hint,
    required TextEditingController controller,
    TextInputType keyboardType = TextInputType.text,
    List<TextInputFormatter>? inputFormatters,
  }) {
    return Container(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Colors.white12)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          SizedBox(
            width: 130,
            child: Text(label,
                style: const TextStyle(color: Colors.white, fontSize: 16)),
          ),
          Expanded(
            child: TextField(
              controller: controller,
              keyboardType: keyboardType,
              inputFormatters: inputFormatters,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                hintText: hint,
                hintStyle:
                    const TextStyle(color: Colors.white38, fontSize: 13),
                border: InputBorder.none,
                isDense: true,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
