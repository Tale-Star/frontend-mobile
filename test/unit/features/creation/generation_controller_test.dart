import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:startale_mobile/features/creation/data/creation_api.dart';
import 'package:startale_mobile/features/creation/data/creation_models.dart';
import 'package:startale_mobile/features/creation/presentation/generation_controller.dart';

void main() {
  test(
    'image fields use backend aliases and free mode omits guided fields',
    () {
      const character = 'Ada';
      const scenario = CreationResource(
        id: 'scenario',
        name: 'Bosque',
        visualDescription: 'Abetos y un sendero iluminado',
      );
      const style = CreationResource(id: 'style', name: 'Flat Anime Style');

      expect(
        imageGenerationPayload(
          action: ' Ada lee ',
          scenario: scenario,
          style: style,
          characters: [character],
          objects: ['libro'],
          seed: 42,
        ),
        {
          'Action': 'Ada lee',
          'Emotion': '',
          'Scene': 'Abetos y un sendero iluminado',
          'Moment': '',
          'Extra': '',
          'FreePrompt': '',
          'Style': 'Flat Anime Style',
          'Characters': [character],
          'Objects': ['libro'],
          'Seed': 42,
        },
      );
      expect(
        imageGenerationPayload(
          guided: false,
          action: 'Ignorar',
          freePrompt: '@Ada encuentra un libro',
          characters: [character],
          style: style,
        ),
        containsPair('FreePrompt', '@Ada encuentra un libro'),
      );
      expect(
        imageGenerationPayload(
          guided: false,
          characters: [character],
          scenario: scenario,
        ),
        allOf(
          containsPair('Characters', <String>[]),
          containsPair('Scene', ''),
        ),
      );
    },
  );

  test(
    'retries a transient poll on the same job and saves the generated asset once',
    () async {
      final requests = <RequestOptions>[];
      var polls = 0;
      final dio = Dio(BaseOptions(baseUrl: 'https://backend.example'));
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            requests.add(request);
            if (request.path == '/api/v1/generations/music') {
              handler.resolve(
                Response(
                  requestOptions: request,
                  statusCode: 202,
                  data: {'id': 'music-job', 'status': 'Pending'},
                ),
              );
            } else if (request.path == '/api/v1/generations/music-job') {
              if (++polls == 1) {
                handler.reject(
                  DioException.badResponse(
                    statusCode: 503,
                    requestOptions: request,
                    response: Response(
                      requestOptions: request,
                      statusCode: 503,
                    ),
                  ),
                );
              } else {
                handler.resolve(
                  Response(
                    requestOptions: request,
                    statusCode: 200,
                    data: {
                      'id': 'music-job',
                      'status': 'Succeeded',
                      'result': {
                        'asset_id': 'music-asset',
                        'media_type': 'audio/flac',
                      },
                    },
                  ),
                );
              }
            } else if (request.path == '/api/v1/library') {
              handler.resolve(
                Response(requestOptions: request, statusCode: 201, data: {}),
              );
            } else {
              handler.reject(DioException(requestOptions: request));
            }
          },
        ),
      );
      final controller = GenerationController(
        CreationApi(dio),
        pollInterval: Duration.zero,
      );
      addTearDown(() {
        controller.dispose();
        dio.close(force: true);
      });
      final completed = Completer<void>();
      controller.addListener(() {
        if (!controller.busy && !completed.isCompleted) completed.complete();
      });

      Future<void> start() => controller.start(
        kind: GenerationKind.music,
        payload: {
          'Duration': 30,
          'Bpm': 100,
          'Language': 'Español',
          'Output': 'instrumental',
        },
        name: 'Tema de exploración',
        description: 'Piano y cuerdas suaves',
      );

      await start();
      expect(controller.job?.status, GenerationStatus.pending);
      expect(controller.busy, isTrue);
      await start();
      await completed.future.timeout(const Duration(seconds: 5));
      expect(controller.job?.status, GenerationStatus.succeeded);
      expect(controller.assetId, 'music-asset');
      expect(controller.job?.mediaType, 'audio/flac');
      expect(polls, 2);

      expect(await controller.saveResult(), isTrue);
      expect(await controller.saveResult(), isFalse);
      expect(requests.map((request) => '${request.method} ${request.path}'), [
        'POST /api/v1/generations/music',
        'GET /api/v1/generations/music-job',
        'GET /api/v1/generations/music-job',
        'POST /api/v1/library',
      ]);
      expect(requests.last.data, {
        'type': 'music',
        'resource_id': 'music-asset',
        'name': 'Tema de exploración',
        'description': 'Piano y cuerdas suaves',
      });
    },
  );

  test('disposing a creator cancels scheduled polling', () async {
    final dio = Dio(BaseOptions(baseUrl: 'https://backend.example'));
    final requests = <RequestOptions>[];
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          requests.add(request);
          handler.resolve(
            Response(
              requestOptions: request,
              statusCode: 202,
              data: {'id': 'pending-image', 'status': 'Pending'},
            ),
          );
        },
      ),
    );
    addTearDown(() => dio.close(force: true));
    final controller = GenerationController(
      CreationApi(dio),
      pollInterval: const Duration(milliseconds: 10),
    );
    await controller.start(
      kind: GenerationKind.image,
      payload: {'FreePrompt': 'Un bosque'},
      name: 'Bosque',
      description: 'Un bosque',
    );
    controller.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 25));
    expect(requests.map((request) => request.path), [
      '/api/v1/generations/images',
    ]);
  });
}
