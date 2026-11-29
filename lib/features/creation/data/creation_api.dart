import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../core/constants/api_constants.dart';
import 'creation_models.dart';

class CreationException implements Exception {
  const CreationException(this.message, {this.status, this.retryable = false});

  final String message;
  final int? status;
  final bool retryable;

  static String messageFor(Object error) => error is CreationException
      ? error.message
      : 'No se pudo completar la solicitud. Inténtalo de nuevo.';
}

/// Endpoints de creación de Tale Star, autenticados por el Dio de la app.
class CreationApi {
  CreationApi(this._dio);

  final Dio _dio;
  final resourceRevision = ValueNotifier(0);
  static const _generations = '${ApiConstants.apiVersion}/generations';

  Future<CreationJob> submit(
    GenerationKind kind,
    Map<String, dynamic> payload, {
    required CancelToken cancelToken,
  }) async => CreationJob.fromJson(
    await _object(
      _dio.post(
        '$_generations/${kind.endpoint}',
        data: payload,
        cancelToken: cancelToken,
      ),
    ),
  );

  Future<CreationJob> getJob(
    String id, {
    required CancelToken cancelToken,
  }) async => CreationJob.fromJson(
    await _object(
      _dio.get(
        '$_generations/${Uri.encodeComponent(id)}',
        cancelToken: cancelToken,
      ),
    ),
  );

  Future<List<CreationResource>> listResources(
    CreationResourceKind kind, {
    CancelToken? cancelToken,
  }) => _list(
    _dio.get(
      '${ApiConstants.apiVersion}/${kind.endpoint}',
      cancelToken: cancelToken,
    ),
    CreationResource.fromJson,
  );

  Future<CreationResources> getResources({CancelToken? cancelToken}) async {
    final groups = await Future.wait(
      CreationResourceKind.values.map(
        (kind) => listResources(kind, cancelToken: cancelToken),
      ),
    );
    return CreationResources(
      characters: groups[0],
      scenarios: groups[1],
      styles: groups[2],
    );
  }

  Future<CreationResource> saveResource(
    CreationResourceKind kind,
    Map<String, dynamic> payload, {
    String? id,
    CancelToken? cancelToken,
  }) async {
    final saved = CreationResource.fromJson(
      await _write(
        '${ApiConstants.apiVersion}/${kind.endpoint}',
        payload,
        id,
        cancelToken,
      ),
    );
    resourceRevision.value++;
    return saved;
  }

  Future<void> deleteResource(
    CreationResourceKind kind,
    String id, {
    CancelToken? cancelToken,
  }) async {
    await _delete(
      '${ApiConstants.apiVersion}/${kind.endpoint}/${Uri.encodeComponent(id)}',
      cancelToken,
    );
    resourceRevision.value++;
  }

  Future<List<CreationStory>> listStories({CancelToken? cancelToken}) => _list(
    _dio.get(ApiConstants.stories, cancelToken: cancelToken),
    CreationStory.fromJson,
  );

  Future<CreationStory> saveStory(
    Map<String, dynamic> payload, {
    String? id,
    CancelToken? cancelToken,
  }) async => CreationStory.fromJson(
    await _write(ApiConstants.stories, payload, id, cancelToken),
  );

  Future<void> deleteStory(String id, {CancelToken? cancelToken}) =>
      _delete(ApiConstants.storyDetail(Uri.encodeComponent(id)), cancelToken);

  Future<List<CreationPage>> listPages(
    String storyId, {
    CancelToken? cancelToken,
  }) => _list(
    _dio.get(
      ApiConstants.storyPages(Uri.encodeComponent(storyId)),
      cancelToken: cancelToken,
    ),
    CreationPage.fromJson,
  );

  Future<CreationPage> getPage(
    String storyId,
    String pageId, {
    CancelToken? cancelToken,
  }) async => CreationPage.fromJson(
    await _object(
      _dio.get(_pagePath(storyId, pageId), cancelToken: cancelToken),
    ),
  );

  Future<CreationPage> savePage(
    String storyId,
    Map<String, dynamic> payload, {
    String? id,
    CancelToken? cancelToken,
  }) async => CreationPage.fromJson(
    await _write(
      ApiConstants.storyPages(Uri.encodeComponent(storyId)),
      payload,
      id,
      cancelToken,
    ),
  );

  Future<void> deletePage(
    String storyId,
    String pageId, {
    CancelToken? cancelToken,
  }) => _delete(_pagePath(storyId, pageId), cancelToken);

  Future<void> saveToLibrary({
    required String type,
    required String resourceId,
    required String name,
    required String description,
    CancelToken? cancelToken,
  }) async {
    await _response(
      _dio.post(
        ApiConstants.library,
        data: {
          'type': type,
          'resource_id': resourceId,
          'name': creationLimit(name, 200),
          'description': creationLimit(description, 5000),
        },
        cancelToken: cancelToken,
      ),
    );
  }

  String _pagePath(String storyId, String pageId) =>
      '${ApiConstants.storyPages(Uri.encodeComponent(storyId))}/${Uri.encodeComponent(pageId)}';

  Future<void> _delete(String path, CancelToken? token) async {
    await _response(_dio.delete(path, cancelToken: token));
  }

  Future<Map<String, dynamic>> _write(
    String path,
    Map<String, dynamic> payload,
    String? id,
    CancelToken? token,
  ) => _object(
    id == null
        ? _dio.post(path, data: payload, cancelToken: token)
        : _dio.patch(
            '$path/${Uri.encodeComponent(id)}',
            data: payload,
            cancelToken: token,
          ),
  );

  Future<Map<String, dynamic>> _object(
    Future<Response<dynamic>> request,
  ) async => (await _response(request)).data as Map<String, dynamic>;

  Future<List<T>> _list<T>(
    Future<Response<dynamic>> request,
    T Function(Map<String, dynamic>) parse,
  ) async {
    final rows = (await _response(request)).data as List<dynamic>;
    return rows.map((row) => parse(row as Map<String, dynamic>)).toList();
  }

  Future<Response<dynamic>> _response(Future<Response<dynamic>> request) async {
    try {
      return await request;
    } on DioException catch (error) {
      if (CancelToken.isCancel(error)) rethrow;
      final response = error.response;
      if (response == null) {
        throw const CreationException(
          'No se pudo conectar con el servidor. Revisa tu conexión.',
          retryable: true,
        );
      }
      final status = response.statusCode;
      final body = response.data;
      final details = body is Map ? body['error'] : null;
      final message = details is Map ? details['message'] : null;
      throw CreationException(
        switch (status) {
          401 => 'Tu sesión terminó. Vuelve a iniciar sesión.',
          404 => 'El recurso solicitado ya no está disponible.',
          422 when message is! String =>
            'Revisa los campos y vuelve a intentarlo.',
          _ when message is String && message.isNotEmpty => message,
          _ => 'El servidor no pudo completar la solicitud.',
        },
        status: status,
        retryable: status == 429 || (status != null && status >= 500),
      );
    }
  }
}
