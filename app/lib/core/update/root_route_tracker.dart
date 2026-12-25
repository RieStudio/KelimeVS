import 'dart:async';

import 'package:flutter/widgets.dart';

/// Kök [Navigator] üzerinde ana rotanın (`MainShell` / `isFirst`) en üstte
/// olup olmadığını izleyen [NavigatorObserver].
///
/// Üstte push edilmiş herhangi bir ekran, dialog veya bottom sheet varken
/// [isRootRouteTop] `false` döner.
class RootRouteTracker extends NavigatorObserver {
  final List<Route<dynamic>> _stack = <Route<dynamic>>[];
  final List<VoidCallback> _listeners = <VoidCallback>[];
  bool _notifyScheduled = false;
  bool _lastNotifiedValue = true;
  bool _isDisposed = false;

  /// Senkron olarak kök rotanın en üstte olup olmadığını döner.
  bool get isRootRouteTop => _stack.length <= 1;

  /// Açık rota sayısı (test ve teşhis için).
  int get routeCount => _stack.length;

  void addListener(VoidCallback listener) {
    if (!_listeners.contains(listener)) {
      _listeners.add(listener);
    }
  }

  void removeListener(VoidCallback listener) {
    _listeners.remove(listener);
  }

  void dispose() {
    _isDisposed = true;
    _listeners.clear();
  }

  void _scheduleNotify() {
    if (_isDisposed || _notifyScheduled) return;
    _notifyScheduled = true;
    scheduleMicrotask(() {
      _notifyScheduled = false;
      if (_isDisposed) return;
      final current = isRootRouteTop;
      if (current == _lastNotifiedValue) return;
      _lastNotifiedValue = current;
      for (final listener in List<VoidCallback>.of(_listeners)) {
        listener();
      }
    });
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    _stack.add(route);
    _scheduleNotify();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    _stack.remove(route);
    _scheduleNotify();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didRemove(route, previousRoute);
    _stack.remove(route);
    _scheduleNotify();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
    final idx = oldRoute != null ? _stack.indexOf(oldRoute) : -1;
    if (idx != -1) {
      if (newRoute != null) {
        _stack[idx] = newRoute;
      } else {
        _stack.removeAt(idx);
      }
    } else if (newRoute != null) {
      _stack.add(newRoute);
    }
    _scheduleNotify();
  }
}
