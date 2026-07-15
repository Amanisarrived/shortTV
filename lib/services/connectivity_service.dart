import 'package:connectivity_plus/connectivity_plus.dart';

class ConnectivityService {
  static final ConnectivityService instance = ConnectivityService._();
  ConnectivityService._();

  final Connectivity _connectivity = Connectivity();

  // Internet hai ya nahi check karo
  Future<bool> isConnected() async {
    final result = await _connectivity.checkConnectivity();
    return result.any(
      (r) =>
          r == ConnectivityResult.mobile ||
          r == ConnectivityResult.wifi ||
          r == ConnectivityResult.ethernet,
    );
  }

  // Stream — connectivity changes listen karo
  Stream<bool> get connectivityStream =>
      _connectivity.onConnectivityChanged.map(
        (result) => result.any(
          (r) =>
              r == ConnectivityResult.mobile ||
              r == ConnectivityResult.wifi ||
              r == ConnectivityResult.ethernet,
        ),
      );
}
