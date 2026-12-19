import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'screens/task_list_screen.dart';
import 'services/app_blocker_service.dart';
import 'services/cloud_sync_service.dart';
import 'services/storage_service.dart';

void main() {
  runApp(const SokinFokusApp());
}

class SokinFokusApp extends StatefulWidget {
  final StorageService? storageService;
  final AppBlockerService? blockerService;
  final CloudSyncService? cloudService;
  final DateTime Function()? nowProvider;
  final bool initialAdminMode;
  final bool Function(String password)? adminPasswordVerifier;

  const SokinFokusApp({
    super.key,
    this.storageService,
    this.blockerService,
    this.cloudService,
    this.nowProvider,
    this.initialAdminMode = false,
    this.adminPasswordVerifier,
  });

  @override
  State<SokinFokusApp> createState() => _SokinFokusAppState();
}

class _SokinFokusAppState extends State<SokinFokusApp> {
  late final StorageService _storage;
  ThemeMode _themeMode = ThemeMode.light;

  @override
  void initState() {
    super.initState();
    _storage = widget.storageService ?? StorageService();
    unawaited(_loadThemeMode());
  }

  Future<void> _loadThemeMode() async {
    final isDark = await _storage.loadDarkMode();
    if (!mounted || isDark == null) return;
    setState(() {
      _themeMode = isDark ? ThemeMode.dark : ThemeMode.light;
    });
  }

  void _toggleTheme() {
    final nextIsDark = _themeMode != ThemeMode.dark;
    setState(() {
      _themeMode = nextIsDark ? ThemeMode.dark : ThemeMode.light;
    });
    unawaited(_storage.saveDarkMode(nextIsDark));
  }

  ThemeData _buildTheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final colorScheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF146C5E),
      brightness: brightness,
    ).copyWith(
      primary: isDark ? const Color(0xFF4FD1B5) : const Color(0xFF146C5E),
      onPrimary: isDark ? const Color(0xFF0A241E) : Colors.white,
      secondary: isDark ? const Color(0xFF83C5B8) : const Color(0xFF3E6960),
      tertiary: isDark ? const Color(0xFFF4A261) : const Color(0xFFD96B27),
      tertiaryContainer:
          isDark ? const Color(0xFF4A2E19) : const Color(0xFFFFE8D6),
      onTertiaryContainer:
          isDark ? const Color(0xFFFFD6B5) : const Color(0xFF6B2F08),
      surface: isDark ? const Color(0xFF0E1412) : const Color(0xFFF5F4EF),
      surfaceContainerLowest:
          isDark ? const Color(0xFF16201D) : Colors.white,
      surfaceContainerLow:
          isDark ? const Color(0xFF121A18) : const Color(0xFFEFEEE8),
      surfaceContainerHigh:
          isDark ? const Color(0xFF1E2B27) : const Color(0xFFE7E8E0),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: colorScheme.surface,
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colorScheme.surfaceContainerLow,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: colorScheme.primary, width: 1.5),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Sokin Fokus',
      debugShowCheckedModeBanner: false,
      themeMode: _themeMode,
      theme: _buildTheme(Brightness.light),
      darkTheme: _buildTheme(Brightness.dark),
      home: TaskListScreen(
        isDarkMode: _themeMode == ThemeMode.dark,
        onToggleTheme: _toggleTheme,
        storageService: _storage,
        blockerService: widget.blockerService,
        cloudService: widget.cloudService,
        nowProvider: widget.nowProvider,
        initialAdminMode: widget.initialAdminMode,
        adminPasswordVerifier: widget.adminPasswordVerifier,
      ),
    );
  }
}
