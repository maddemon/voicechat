# Sherpa ONNX 模型文件

此目录需要放入以下模型文件：

## Silero VAD
- `assets/sherpa_models/silero_vad.onnx` (~1MB)
  - 下载: https://github.com/snakers4/silero-vad/raw/master/files/silero_vad.onnx

## SenseVoice ASR
- `assets/sherpa_models/sherpa-onnx-sense-voice-zh-en-ja-ko-yue-2024-07-17/model.int8.onnx` (~239MB)
- `assets/sherpa_models/sherpa-onnx-sense-voice-zh-en-ja-ko-yue-2024-07-17/tokens.txt` (~316KB)
  - 下载: https://hf-mirror.com/csukuangfj/sherpa-onnx-sense-voice-zh-en-ja-ko-yue-2024-07-17

## 步骤
1. 从上述链接下载模型文件
2. 放入对应目录
3. 重新构建 APK

注意: 模型文件较大，不要提交到 git。.gitignore 已排除 .onnx 文件。
