import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

class SherpaOnnxModelManager {
  static const _senseVoiceModelDir =
      'sherpa-onnx-sense-voice-zh-en-ja-ko-yue-2024-07-17';
  static const _sileroVadModelFile = 'silero_vad.onnx';
  static const _modelVersion = '2';
  static const _versionFileName = 'version.txt';

  static const _assetsBase = 'assets/sherpa_models';

  static const _assetFiles = [
    '$_assetsBase/silero_vad.onnx',
    '$_assetsBase/sherpa-onnx-sense-voice-zh-en-ja-ko-yue-2024-07-17/model.int8.onnx',
    '$_assetsBase/sherpa-onnx-sense-voice-zh-en-ja-ko-yue-2024-07-17/tokens.txt',
  ];

  Future<String> get _modelBasePath async {
    final dir = await getApplicationSupportDirectory();
    return '${dir.path}/sherpa_models';
  }

  Future<String> get senseVoiceModelPath async {
    final base = await _modelBasePath;
    return '$base/$_senseVoiceModelDir';
  }

  Future<String> get sileroVadModelPath async {
    final base = await _modelBasePath;
    return '$base/$_sileroVadModelFile';
  }

  Future<String> get _versionFilePath async {
    final base = await _modelBasePath;
    return '$base/$_versionFileName';
  }

  Future<bool> _isVersionMatch() async {
    final path = await _versionFilePath;
    final file = File(path);
    if (!await file.exists()) return false;
    final version = await file.readAsString();
    return version.trim() == _modelVersion;
  }

  Future<void> _writeVersionFile() async {
    final path = await _versionFilePath;
    await File(path).writeAsString(_modelVersion);
  }

  Future<bool> isSenseVoiceModelReady() async {
    final path = await senseVoiceModelPath;
    final dir = Directory(path);
    if (!await dir.exists()) return false;
    return await File('$path/model.int8.onnx').exists() &&
        await File('$path/tokens.txt').exists();
  }

  Future<bool> isSileroVadModelReady() async {
    final path = await sileroVadModelPath;
    return File(path).exists();
  }

  Future<bool> isAllModelsReady() async {
    return await _isVersionMatch() &&
        await isSenseVoiceModelReady() &&
        await isSileroVadModelReady();
  }

  Future<void> extractModelsFromAssets({
    void Function(String status, double progress)? onProgress,
  }) async {
    final basePath = await _modelBasePath;
    final modelDir = '$basePath/$_senseVoiceModelDir';
    await Directory(modelDir).create(recursive: true);

    final targetFiles = <(String, String)>[
      ('$_assetsBase/$_sileroVadModelFile', '$basePath/$_sileroVadModelFile'),
      (
        '$_assetsBase/$_senseVoiceModelDir/model.int8.onnx',
        '$modelDir/model.int8.onnx'
      ),
      ('$_assetsBase/$_senseVoiceModelDir/tokens.txt', '$modelDir/tokens.txt'),
    ];

    for (var i = 0; i < targetFiles.length; i++) {
      final (assetPath, targetPath) = targetFiles[i];
      final file = File(targetPath);

      debugPrint('从 assets 拷贝: $assetPath -> $targetPath');
      final data = await rootBundle.load(assetPath);
      final bytes =
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      debugPrint(
          '  asset 长度: ${data.lengthInBytes}, bytes 长度: ${bytes.length}');
      await file.writeAsBytes(bytes, flush: true);
      final writtenSize = await file.length();
      debugPrint('  写入文件大小: $writtenSize');

      onProgress?.call('解压模型...', (i + 1) / targetFiles.length);
    }

    await _writeVersionFile();
    onProgress?.call('模型就绪', 1.0);
  }
}
