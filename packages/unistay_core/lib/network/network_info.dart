import 'package:connectivity_plus/connectivity_plus.dart';

class NetworkInfo {
  NetworkInfo(this._connectivity);
  final Connectivity _connectivity;

  Future<bool> get isConnected async =>
      (await _connectivity.checkConnectivity())
          .any((result) => result != ConnectivityResult.none);
}
