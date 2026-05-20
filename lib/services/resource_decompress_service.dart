import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ResourceDecompressService {
  static const String _versionKey = 'resource_version';
  static const String _decompressCompletedKey = 'decompress_completed';
  static const String _lastDecompressTimeKey = 'last_decompress_time';

  String? _cachedVersion;
  bool? _cachedCompleted;

  String? get currentVersion => _cachedVersion;

  Future<bool> needsDecompress({required String currentAppVersion}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _cachedVersion = prefs.getString(_versionKey);
      _cachedCompleted = prefs.getBool(_decompressCompletedKey);

      if (_cachedVersion == null) {
        debugPrint('[ResourceDecompress] 首次安装，需要解压');
        return true;
      }

      if (_cachedVersion != currentAppVersion) {
        debugPrint(
            '[ResourceDecompress] 资源版本变更 ($_cachedVersion -> $currentAppVersion)，需要解压');
        return true;
      }

      if (_cachedCompleted != true) {
        debugPrint('[ResourceDecompress] 上次解压未完成，需要重新解压');
        return true;
      }

      debugPrint('[ResourceDecompress] 常规启动，无需解压 (version=$_cachedVersion)');
      return false;
    } catch (e) {
      debugPrint('[ResourceDecompress] 版本记录读取失败，视为需要解压: $e');
      return true;
    }
  }

  Future<void> recordDecompressComplete(String version) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_versionKey, version);
      await prefs.setBool(_decompressCompletedKey, true);
      await prefs.setString(
          _lastDecompressTimeKey, DateTime.now().toIso8601String());
      _cachedVersion = version;
      _cachedCompleted = true;
      debugPrint('[ResourceDecompress] 解压完成记录: version=$version');
    } catch (e) {
      debugPrint('[ResourceDecompress] 记录解压完成失败: $e');
    }
  }

  Future<void> recordDecompressStarted(String version) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_versionKey, version);
      await prefs.setBool(_decompressCompletedKey, false);
      _cachedVersion = version;
      _cachedCompleted = false;
    } catch (e) {
      debugPrint('[ResourceDecompress] 记录解压开始失败: $e');
    }
  }
}
