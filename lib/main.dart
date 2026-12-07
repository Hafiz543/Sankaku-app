import 'package:flutter/material.dart';

import 'services/api.dart';
import 'services/follow_store.dart';
import 'services/settings_store.dart';
import 'ui/home_page.dart';

/// Sankaku versi Fiz — dibangun dari nol, tanpa AI Companion,
/// Plus, dan Premium. Login ditunda (tab Mengikuti memakai tag lokal).
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = await AppSettings.create();
  final followStore = await LocalFollowStore.create();
  runApp(SankakuApp(
    // Proxy dibaca dari setelan setiap kali dipakai (bukan sekali
    // saat start), supaya perubahan URL Proxy di drawer langsung
    // berlaku tanpa restart aplikasi.
    api: SankakuApi(proxyUrlProvider: () => settings.proxyUrl),
    followStore: followStore,
    settings: settings,
  ));
}

class SankakuApp extends StatelessWidget {
  const SankakuApp({
    super.key,
    required this.api,
    required this.followStore,
    required this.settings,
  });

  final SankakuApi api;
  final FollowStore followStore;
  final AppSettings settings;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Sankaku Fiz',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF303030),
        primaryColor: const Color(0xFFFF8C00),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFFFF8C00),
          secondary: Color(0xFFFF8C00),
        ),
        useMaterial3: true,
      ),
      home: HomePage(
        api: api,
        followStore: followStore,
        settings: settings,
      ),
    );
  }
}
