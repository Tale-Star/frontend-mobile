import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../data/creation_api.dart';
import '../data/creation_models.dart';

class ResourceController extends ChangeNotifier {
  ResourceController(this.api) {
    api.resourceRevision.addListener(reload);
    unawaited(reload());
  }

  final CreationApi api;
  CancelToken? _token;
  CreationResources resources = const CreationResources();
  bool loading = true;
  String? error;

  Future<void> reload() async {
    _token?.cancel();
    final token = _token = CancelToken();
    loading = true;
    error = null;
    notifyListeners();
    try {
      final updated = await api.getResources(cancelToken: token);
      if (!token.isCancelled) resources = updated;
    } catch (cause) {
      if (!token.isCancelled) error = CreationException.messageFor(cause);
    } finally {
      if (!token.isCancelled) {
        loading = false;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    api.resourceRevision.removeListener(reload);
    _token?.cancel();
    super.dispose();
  }
}
