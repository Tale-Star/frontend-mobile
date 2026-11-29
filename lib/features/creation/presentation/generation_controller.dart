import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../data/creation_api.dart';
import '../data/creation_models.dart';

typedef GenerationCompletion =
    Future<void> Function(String assetId, CancelToken cancelToken);

class GenerationController extends ChangeNotifier {
  GenerationController(
    this.api, {
    this.pollInterval = const Duration(milliseconds: 2500),
  });

  final CreationApi api;
  final Duration pollInterval;
  final CancelToken _token = CancelToken();
  Timer? _timer;
  int _failures = 0;
  GenerationCompletion? _complete;
  GenerationKind? _kind;

  CreationJob? job;
  bool busy = false;
  bool saving = false;
  bool saved = false;
  String? error;
  String? saveError;
  String name = '';
  String description = '';

  String? get assetId =>
      job?.status == GenerationStatus.succeeded ? job?.assetId : null;
  bool get canResume => !busy && (job?.isPending ?? false);
  bool get canRetryCompletion =>
      !busy && error != null && assetId != null && _complete != null;

  Future<void> start({
    required GenerationKind kind,
    required Map<String, dynamic> payload,
    required String name,
    required String description,
    GenerationCompletion? onComplete,
  }) async {
    if (busy || saving || _token.isCancelled) return;
    _kind = kind;
    _complete = onComplete;
    _failures = 0;
    this.name = name;
    this.description = description;
    job = null;
    error = null;
    saveError = null;
    saved = false;
    busy = true;
    notifyListeners();
    try {
      final created = await api.submit(kind, payload, cancelToken: _token);
      if (!_token.isCancelled) await _accept(created);
    } catch (cause) {
      if (!_token.isCancelled) _stop(CreationException.messageFor(cause));
    }
  }

  void resume() {
    if (!canResume || _token.isCancelled) return;
    _failures = 0;
    busy = true;
    error = null;
    notifyListeners();
    _schedule(Duration.zero);
  }

  Future<void> retryCompletion() async {
    if (!canRetryCompletion || _token.isCancelled) return;
    busy = true;
    error = null;
    notifyListeners();
    await _finish(assetId!);
  }

  void _schedule(Duration delay) {
    _timer?.cancel();
    _timer = Timer(delay, () => unawaited(_poll()));
  }

  Future<void> _poll() async {
    final current = job;
    if (_token.isCancelled || current == null) return;
    try {
      final updated = await api.getJob(current.id, cancelToken: _token);
      if (_token.isCancelled) return;
      _failures = 0;
      await _accept(updated);
    } catch (cause) {
      if (_token.isCancelled) return;
      if (cause is CreationException && cause.retryable) {
        _failures++;
        if (_failures <= 8) {
          final delay = (1500 * (1 << (_failures - 1))).clamp(1500, 15000);
          _schedule(Duration(milliseconds: delay));
          return;
        }
        _stop(
          'No se pudo consultar la generación. Puedes retomar el seguimiento.',
        );
        return;
      }
      _stop(CreationException.messageFor(cause));
    }
  }

  Future<void> _accept(CreationJob updated) async {
    job = updated;
    switch (updated.status) {
      case GenerationStatus.pending:
      case GenerationStatus.processing:
        notifyListeners();
        _schedule(pollInterval);
      case GenerationStatus.failed:
        _stop(updated.error ?? 'No se pudo completar la generación.');
      case GenerationStatus.succeeded:
        final id = updated.assetId;
        if (id == null) {
          _stop('La generación terminó sin devolver el archivo.');
          return;
        }
        await _finish(id);
    }
  }

  Future<void> _finish(String id) async {
    try {
      await _complete?.call(id, _token);
      if (!_token.isCancelled) _stop();
    } catch (cause) {
      if (!_token.isCancelled) _stop(CreationException.messageFor(cause));
    }
  }

  void _stop([String? message]) {
    error = message;
    busy = false;
    notifyListeners();
  }

  Future<bool> saveResult() async {
    final id = assetId;
    final kind = _kind;
    if (id == null || kind == null || saving || saved || _token.isCancelled) {
      return false;
    }
    saving = true;
    saveError = null;
    notifyListeners();
    try {
      await api.saveToLibrary(
        type: kind.libraryType,
        resourceId: id,
        name: name,
        description: description,
        cancelToken: _token,
      );
      saved = true;
    } on CreationException catch (cause) {
      if (cause.status == 409) {
        saved = true;
      } else {
        saveError = cause.message;
      }
    } catch (cause) {
      if (!_token.isCancelled) saveError = CreationException.messageFor(cause);
    } finally {
      saving = false;
      if (!_token.isCancelled) notifyListeners();
    }
    return saved && !_token.isCancelled;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _token.cancel();
    super.dispose();
  }
}
