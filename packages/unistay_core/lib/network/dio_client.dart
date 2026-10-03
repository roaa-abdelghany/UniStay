import 'package:dio/dio.dart';

class DioClient {
  DioClient(
      {required String baseUrl, List<Interceptor> interceptors = const []})
      : dio = Dio(BaseOptions(
            baseUrl: baseUrl,
            connectTimeout: const Duration(seconds: 30),
            receiveTimeout: const Duration(seconds: 30))) {
    dio.interceptors.addAll(interceptors);
  }

  final Dio dio;
}
