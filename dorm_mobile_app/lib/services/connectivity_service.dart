import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:get/get.dart';

/// Tracks online/offline state and notifies listeners when connectivity
/// changes. `isOnline` is a reactive GetX observable so the UI can show the
/// status indicator directly.
class ConnectivityService extends GetxService {
  final Connectivity _connectivity = Connectivity();
  StreamSubscription<List<ConnectivityResult>>? _subscription;

  final isOnline = true.obs;
  final connectivityTypes = RxList<ConnectivityResult>();
  final _onlineCallbacks = <Future<void> Function()>[];

  @override
  void onInit() {
    super.onInit();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    try {
      final results = await _connectivity.checkConnectivity();
      _update(results);
      _subscription = _connectivity.onConnectivityChanged.listen(_update);
    } catch (_) {
      // On web/test platforms where connectivity_plus is unavailable, assume
      // online and let API failures drive the offline state.
      isOnline.value = true;
    }
  }

  void _update(List<ConnectivityResult> results) {
    connectivityTypes.assignAll(results);
    final online =
        results.isNotEmpty &&
        !results.every((r) => r == ConnectivityResult.none);
    if (online != isOnline.value) {
      isOnline.value = online;
      if (online) {
        for (final cb in _onlineCallbacks) {
          cb();
        }
      }
    }
  }

  /// Register a callback fired whenever connectivity returns.
  void onReconnect(Future<void> Function() callback) {
    _onlineCallbacks.add(callback);
  }

  void markOffline() => isOnline.value = false;
  void markOnline() => isOnline.value = true;

  @override
  void onClose() {
    _subscription?.cancel();
    super.onClose();
  }
}
