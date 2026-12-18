import 'package:dio/dio.dart';

class ApiException implements Exception {
  final String message;
  final int? statusCode;
  final dynamic responseData;

  ApiException(this.message, {this.statusCode, this.responseData});

  factory ApiException.fromDioError(DioException error) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
        return ApiException("Connection timeout");
      case DioExceptionType.receiveTimeout:
        return ApiException("Receive timeout");
      case DioExceptionType.badResponse:
        final code = error.response?.statusCode;
        final data = error.response?.data;
        String msg = 'Server error';
        if (code == 413) {
          msg = 'Uploaded file is too large for the server. Please use a smaller image.';
        } else if (data is Map) {
          final rawMsg = data['message']?.toString();
          final errors = data['errors'];
          if (errors is Map && errors.isNotEmpty) {
            final firstList = errors.values.first;
            if (firstList is List && firstList.isNotEmpty) {
              msg = firstList.first.toString();
            } else if (rawMsg != null && rawMsg.isNotEmpty) {
              msg = rawMsg;
            }
          } else if (rawMsg != null && rawMsg.isNotEmpty) {
            msg = rawMsg;
          }
        }
        return ApiException("[$code] $msg", statusCode: code, responseData: data);
      case DioExceptionType.cancel:
        return ApiException("Request cancelled");
      default:
        return ApiException(error.message ?? "Unexpected error occurred");
    }
  }

  @override
  String toString() => message;
}
