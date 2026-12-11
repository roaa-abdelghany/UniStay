/// Starts a web app's page afresh, at the app's first address. Does nothing elsewhere.
library;

export 'page_restart_stub.dart' if (dart.library.js_interop) 'page_restart_web.dart';
