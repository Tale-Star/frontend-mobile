import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:startale_mobile/features/creation/data/creation_api.dart';
import 'package:startale_mobile/features/creation/presentation/screens/story_creation_screen.dart';
import 'package:startale_mobile/features/creation/presentation/widgets/creation_form_widgets.dart';

void main() {
  testWidgets(
    'narrative edits feed the illustration job, which stays on its original page',
    (tester) async {
      final dio = Dio(BaseOptions(baseUrl: 'https://backend.example'));
      addTearDown(() => dio.close(force: true));
      final requests = <RequestOptions>[];
      final page1 = <String, dynamic>{
        'id': 'page-1',
        'story_id': 'story-1',
        'page_number': 1,
        'action': 'Ada mira el cielo',
        'text': 'Texto anterior',
        'visual_config': {'existing_key': 'keep'},
        'character_ids': <String>[],
      };
      final page2 = <String, dynamic>{
        'id': 'page-2',
        'story_id': 'story-1',
        'page_number': 2,
        'action': '',
        'text': 'Segunda página',
        'visual_config': <String, dynamic>{},
        'character_ids': <String>[],
      };
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            requests.add(request);
            final Object? data;
            switch ((request.method, request.path)) {
              case ('GET', '/api/v1/characters'):
              case ('GET', '/api/v1/scenarios'):
              case ('GET', '/api/v1/style-profiles'):
                data = <Object>[];
              case ('GET', '/api/v1/stories'):
                data = [
                  {'id': 'story-1', 'title': 'La pequeña exploradora'},
                ];
              case ('GET', '/api/v1/stories/story-1/pages'):
                data = [page1, page2];
              case ('GET', '/api/v1/stories/story-1/pages/page-1'):
                data = page1;
              case ('PATCH', '/api/v1/stories/story-1/pages/page-1'):
                page1.addAll(request.data as Map<String, dynamic>);
                data = page1;
              case ('POST', '/api/v1/generations/images'):
                data = {'id': 'illustration-job', 'status': 'Pending'};
              case ('GET', '/api/v1/generations/illustration-job'):
                data = {
                  'id': 'illustration-job',
                  'status': 'Succeeded',
                  'result': {'asset_id': 'illustration-asset'},
                };
              default:
                handler.reject(DioException(requestOptions: request));
                return;
            }
            handler.resolve(
              Response(requestOptions: request, statusCode: 200, data: data),
            );
          },
        ),
      );

      await tester.pumpWidget(
        MaterialApp(home: StoryCreationScreen(api: CreationApi(dio))),
      );
      await tester.pumpAndSettle();
      final narrative = find.widgetWithText(
        CreationMentionField,
        'Texto de la página',
      );
      await tester.ensureVisible(narrative);
      await tester.enterText(
        find.descendant(of: narrative, matching: find.byType(TextField)),
        'Ada ve una estrella brillante.',
      );
      await tester.pump();

      final generate = find.text('Generar ilustración');
      await tester.ensureVisible(generate);
      await tester.tap(generate);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));

      final submitted = requests.singleWhere(
        (request) => request.path.endsWith('/generations/images'),
      );
      expect(
        submitted.data,
        containsPair('FreePrompt', 'Ada ve una estrella brillante.'),
      );

      final secondPage = find.widgetWithText(ChoiceChip, 'Página 2');
      await tester.ensureVisible(secondPage);
      await tester.tap(secondPage);
      await tester.pump();
      expect(find.text('Editar página 2'), findsOneWidget);

      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(page1['text'], 'Ada ve una estrella brillante.');
      expect(
        page1['visual_config'],
        containsPair('asset_id', 'illustration-asset'),
      );
      expect(page1['visual_config'], containsPair('existing_key', 'keep'));
      expect(page2['visual_config'], isEmpty);
      expect(find.text('Ilustración guardada en la página'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
