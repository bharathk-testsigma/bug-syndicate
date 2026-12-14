import 'package:flutter/widgets.dart';

import '../api/client.dart';
import '../ui/widgets.dart';
import 'session.dart';

/// Gives every screen the API client, the session and the toaster.
class AppScope extends InheritedWidget {
  const AppScope({super.key, required this.api, required this.session, required this.toaster, required super.child});

  final Api api;
  final Session session;
  final Toaster toaster;

  static AppScope of(BuildContext context) {
    final s = context.getInheritedWidgetOfExactType<AppScope>();
    assert(s != null, 'AppScope missing');
    return s!;
  }

  @override
  bool updateShouldNotify(AppScope oldWidget) => api != oldWidget.api || session != oldWidget.session || toaster != oldWidget.toaster;
}

extension ScopeX on BuildContext {
  Api get api => AppScope.of(this).api;
  Session get session => AppScope.of(this).session;
  Toaster get toast => AppScope.of(this).toaster;
}

/// Field errors from an ApiError with a field, else a form-level message.
({String? field, String message, String? code}) splitError(Object e) {
  if (e is ApiError) return (field: e.field, message: e.message, code: e.code);
  return (field: null, message: 'Something went wrong. Please try again.', code: null);
}
