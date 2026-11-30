import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:dynamics/core/theme.dart';
import 'package:dynamics/services/storage_service.dart';
import 'package:dynamics/services/metadata_service.dart';
import 'package:dynamics/providers/library_provider.dart';
import 'package:dynamics/providers/player_provider.dart';
import 'package:dynamics/providers/profile_provider.dart';
import 'package:dynamics/ui/widgets/dynamics_logo.dart';
import 'package:dynamics/ui/screens/splash_screen.dart';
import 'package:dynamics/ui/screens/main_scaffold.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late StorageService storage;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('dynamics_splash_test_');
    storage = StorageService.instance;
    await storage.init(customPath: tempDir.path);
  });

  tearDown(() async {
    await storage.clearAll();
    await storage.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  group('DynamicsLogo Widget Tests', () {
    testWidgets('Renders dynamics wordmark and green dot', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: DynamicsLogo(fontSize: 32),
          ),
        ),
      );

      expect(find.text('dynamics'), findsOneWidget);
      expect(find.text('.'), findsOneWidget);
      expect(find.text('AD-FREE OFFLINE MUSIC'), findsNothing);
    });

    testWidgets('Renders tagline when showTagline is true', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: DynamicsLogo(fontSize: 40, showTagline: true),
          ),
        ),
      );

      expect(find.text('dynamics'), findsOneWidget);
      expect(find.text('.'), findsOneWidget);
      expect(find.text('AD-FREE OFFLINE MUSIC'), findsOneWidget);
    });
  });

  group('SplashScreen Widget Tests', () {
    testWidgets('Renders animated logo and transitions to MainScaffold', (tester) async {
      final libraryProvider = LibraryProvider(
        storageService: storage,
        metadataService: MetadataService.instance,
      );
      final playerProvider = PlayerProvider(storageService: storage);
      final profileProvider = ProfileProvider(storageService: storage);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: libraryProvider),
            ChangeNotifierProvider.value(value: playerProvider),
            ChangeNotifierProvider.value(value: profileProvider),
          ],
          child: MaterialApp(
            theme: DynamicsTheme.themeData,
            home: const SplashScreen(duration: Duration(milliseconds: 500)),
          ),
        ),
      );

      // Verify splash screen displays logo and tagline initially
      expect(find.byType(DynamicsLogo), findsOneWidget);
      expect(find.text('dynamics'), findsOneWidget);
      expect(find.text('.'), findsOneWidget);

      // Advance clock past splash duration to trigger navigation
      await tester.pumpAndSettle(const Duration(milliseconds: 600));

      // Verify transition to MainScaffold
      expect(find.byType(MainScaffold), findsOneWidget);
    });
  });
}
