import 'dart:js_interop';

@JS('window.history.replaceState')
external void _replaceState(JSAny? data, String title, String url);

@JS('window.location.pathname')
external String get _path;

@JS('window.location.reload')
external void _reload();

/// See `page_restart.dart`. The route of the page being left (after the `#`) is dropped.
void restartPage() {
  _replaceState(null, '', _path);
  _reload();
}
