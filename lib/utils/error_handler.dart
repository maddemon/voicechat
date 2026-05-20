import 'package:flutter/foundation.dart';
import 'app_error.dart';

/// 统一错误处理工具
class ErrorHandler {
  ErrorHandler._();

  /// 处理异常并返回用户友好的错误消息
  static String handleError(dynamic error, [StackTrace? stackTrace]) {
    if (error is AppException) {
      _logError(
          error.code, error.message, error.originalError, error.stackTrace);
      return error.userMessage;
    }

    if (error is Exception || error is Error) {
      const code = AppErrorCode.unknown;
      final message = _extractErrorMessage(error);
      _logError(code, message, error, stackTrace);
      return '操作失败：$message';
    }

    final message = error?.toString() ?? '未知错误';
    _logError(AppErrorCode.unknown, message, error, stackTrace);
    return '操作失败：$message';
  }

  /// 将异常转换为 AppException
  static AppException toAppException(dynamic error,
      {String? code, String? message}) {
    if (error is AppException) {
      return error;
    }

    return AppException(
      code: code ?? AppErrorCode.unknown,
      message: message ?? _extractErrorMessage(error),
      originalError: error,
    );
  }

  /// 提取错误消息
  static String _extractErrorMessage(dynamic error) {
    if (error is Exception || error is Error) {
      final str = error.toString();
      // 移除 "Exception: " 或 "Error: " 前缀
      return str.replaceFirst(RegExp(r'^(Exception|Error):\s*'), '');
    }
    return error?.toString() ?? '未知错误';
  }

  /// 记录错误日志
  static void _logError(
    String code,
    String message,
    dynamic originalError,
    StackTrace? stackTrace,
  ) {
    if (kDebugMode) {
      debugPrint('''
════════════════════════════════════════════
Error Code: $code
Message: $message
Original Error: $originalError
Stack Trace:
$stackTrace
════════════════════════════════════════════
''');
    }
    // TODO: 在生产环境中，可以将错误上报到错误追踪服务（如 Sentry）
  }
}
