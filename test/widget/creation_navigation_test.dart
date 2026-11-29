import 'dart:typed_data';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:startale_mobile/core/router/app_router.dart';
import 'package:startale_mobile/core/router/route_names.dart';
import 'package:startale_mobile/core/storage/preferences_service.dart';
import 'package:startale_mobile/core/storage/secure_storage_service.dart';
import 'package:startale_mobile/core/theme/app_theme.dart';
import 'package:startale_mobile/features/creation/data/creation_api.dart';
import 'package:startale_mobile/features/creation/presentation/screens/image_creation_screen.dart';
import 'package:startale_mobile/features/creation/presentation/screens/music_creation_screen.dart';
import 'package:startale_mobile/features/creation/presentation/screens/story_creation_screen.dart';
import 'package:startale_mobile/features/library/presentation/cubit/library_cubit.dart';
import 'package:startale_mobile/features/library/presentation/cubit/library_state.dart';
import 'package:startale_mobile/features/library/presentation/screens/library_screen.dart';
import 'package:startale_mobile/features/library/presentation/screens/stories_tab_screen.dart';
import 'package:startale_mobile/features/music/presentation/cubit/music_player_cubit.dart';
import 'package:startale_mobile/features/music/presentation/cubit/music_player_state.dart';
import 'package:startale_mobile/injection.dart';

class MockStorage extends Mock implements SecureStorageService {}

class MockPreferences extends Mock implements PreferencesService {}

class MockLibraryCubit extends Mock implements LibraryCubit {}

class MockMusicCubit extends Mock implements MusicPlayerCubit {}

class EmptyCatalogAdapter implements HttpClientAdapter {
  int submittedJobs = 0;
  int polledJobs = 0;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<dynamic>? cancelFuture,
  ) async {
    if (options.method == 'POST' &&
        options.path.endsWith('/generations/images')) {
      submittedJobs++;
      return ResponseBody.fromString(
        jsonEncode({'id': 'job-fixture', 'status': 'Pending'}),
        202,
        headers: {
          'content-type': ['application/json'],
        },
      );
    }
    if (options.path.endsWith('/generations/job-fixture')) {
      polledJobs++;
      return ResponseBody.fromString(
        jsonEncode({
          'id': 'job-fixture',
          'status': 'Failed',
          'error_message': 'La solicitud de prueba terminó.',
        }),
        200,
        headers: {
          'content-type': ['application/json'],
        },
      );
    }
    return ResponseBody.fromString(
      jsonEncode(switch (options.path.split('/').last) {
        'characters' => [
          {
            'id': 'character-fixture',
            'name': 'Ada',
            'description': 'Una exploradora curiosa',
            'visual_description': 'Chaqueta amarilla',
          },
        ],
        'scenarios' => [
          {
            'id': 'scenario-fixture',
            'name': 'Jardín',
            'visual_description': 'Flores y árboles de colores',
          },
        ],
        'style-profiles' => [
          {'id': 'style-one', 'name': 'Amelicart Illustration'},
          {'id': 'style-two', 'name': 'Flat Anime Style'},
          {'id': 'style-three', 'name': 'Flat Color'},
        ],
        _ => [],
      }),
      200,
      headers: {
        'content-type': ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppRouter appRouter;
  late Dio dio;
  late MockPreferences preferences;
  late MockLibraryCubit library;
  late MockMusicCubit music;
  late EmptyCatalogAdapter adapter;

  setUp(() async {
    await resetDependencies();
    final storage = MockStorage();
    preferences = MockPreferences();
    library = MockLibraryCubit();
    music = MockMusicCubit();
    when(() => storage.hasToken()).thenAnswer((_) async => true);
    when(() => preferences.isChildModeActive).thenReturn(false);
    when(() => preferences.currentUserId).thenReturn('test-user');
    when(() => library.state).thenReturn(const LibraryInitial());
    when(() => library.stream).thenAnswer((_) => const Stream.empty());
    when(
      () => library.loadLibrary(type: any(named: 'type')),
    ).thenAnswer((_) async {});
    when(() => library.loadLibrary()).thenAnswer((_) async {});
    when(() => music.state).thenReturn(const MusicPlayerState());
    when(() => music.stream).thenAnswer((_) => const Stream.empty());
    adapter = EmptyCatalogAdapter();
    dio = Dio(BaseOptions(baseUrl: 'https://backend.example'))
      ..httpClientAdapter = adapter;
    sl.registerSingleton<CreationApi>(CreationApi(dio));
    sl.registerSingleton<LibraryCubit>(library);
    appRouter = AppRouter(
      secureStorageService: storage,
      preferencesService: preferences,
    );
  });

  tearDown(() async {
    appRouter.router.dispose();
    dio.close(force: true);
    await resetDependencies();
  });

  Future<void> mount(WidgetTester tester, String route) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    appRouter.router.go(route);
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<LibraryCubit>.value(value: library),
          BlocProvider<MusicPlayerCubit>.value(value: music),
        ],
        child: MaterialApp.router(
          theme: AppTheme.lightTheme,
          routerConfig: appRouter.router,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'three bottom tabs open creators while library stays a collection',
    (tester) async {
      await mount(tester, RouteNames.imagesPath);
      expect(find.byType(ImageCreationScreen), findsOneWidget);
      appRouter.router.go(RouteNames.storiesPath);
      await tester.pumpAndSettle();
      expect(find.byType(StoryCreationScreen), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(BottomNavigationBar),
          matching: find.text('Música'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(MusicCreationScreen), findsOneWidget);
      appRouter.router.go(RouteNames.libraryPath);
      await tester.pumpAndSettle();
      expect(find.byType(LibraryScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'child fallback retains story consumption and cannot open a creator',
    (tester) async {
      when(() => preferences.isChildModeActive).thenReturn(true);
      when(
        () => preferences.childModeRouteContext,
      ).thenReturn(RouteNames.storiesPath);
      await mount(tester, RouteNames.imagesPath);
      expect(find.byType(StoriesTabScreen), findsOneWidget);
      expect(find.byType(ImageCreationScreen), findsNothing);
      expect(find.byType(StoryCreationScreen), findsNothing);
      expect(find.byType(BottomNavigationBar), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'switching bottom tabs keeps the image draft and the music draft independently',
    (tester) async {
      await mount(tester, RouteNames.imagesPath);
      final imageField = find.byKey(const Key('image_action'));
      await tester.ensureVisible(imageField);
      await tester.enterText(imageField, 'Un conejo mira las estrellas');
      appRouter.router.go(RouteNames.musicPath);
      await tester.pumpAndSettle();
      final musicField = find.byKey(const Key('music_caption'));
      await tester.ensureVisible(musicField);
      await tester.enterText(musicField, 'Una canción alegre para jugar');
      await tester.tap(
        find.descendant(
          of: find.byType(BottomNavigationBar),
          matching: find.text('Imágenes'),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<EditableText>(
              find.descendant(
                of: find.byKey(const Key('image_action')),
                matching: find.byType(EditableText),
              ),
            )
            .controller
            .text,
        'Un conejo mira las estrellas',
      );
      await tester.tap(
        find.descendant(
          of: find.byType(BottomNavigationBar),
          matching: find.text('Música'),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<EditableText>(
              find.descendant(
                of: find.byKey(const Key('music_caption')),
                matching: find.byType(EditableText),
              ),
            )
            .controller
            .text,
        'Una canción alegre para jugar',
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('an image job keeps polling while another bottom tab is open', (
    tester,
  ) async {
    await mount(tester, RouteNames.imagesPath);
    await tester.ensureVisible(find.byKey(const Key('image_action')));
    await tester.enterText(
      find.byKey(const Key('image_action')),
      'Una escena de prueba',
    );
    await tester.scrollUntilVisible(
      find.byKey(const Key('image_generate')),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const Key('image_generate')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(
      find.descendant(
        of: find.byType(BottomNavigationBar),
        matching: find.text('Música'),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(adapter.submittedJobs, 1);
    expect(adapter.polledJobs, 1);
    await tester.tap(
      find.descendant(
        of: find.byType(BottomNavigationBar),
        matching: find.text('Imágenes'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('La solicitud de prueba terminó.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('creator layouts remain usable at 320 pixels with larger text', (
    tester,
  ) async {
    await mount(tester, RouteNames.imagesPath);
    tester.view.physicalSize = const Size(320, 740);
    tester.platformDispatcher.textScaleFactorTestValue = 1.35;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    appRouter.router.go(RouteNames.musicPath);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('music_generate')),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tester.takeException(), isNull);
    appRouter.router.go(RouteNames.storiesPath);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('create_story')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
