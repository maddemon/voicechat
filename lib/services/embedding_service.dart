import 'dart:async';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

class EmbeddingService {
  final String baseUrl;
  final String apiKey;
  final String model;
  final String endpoint;
  final Dio _dio;

  int? _cachedDimension;

  int? get dimension => _cachedDimension;

  bool get isConfigured => apiKey.isNotEmpty;

  EmbeddingService({
    required this.baseUrl,
    required this.apiKey,
    required this.model,
    this.endpoint = '/v1/embeddings',
    Dio? dio,
  }) : _dio = dio ??
            Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 30),
            ));

  Future<List<double>> embed(String text) async {
    if (!isConfigured) throw StateError('EmbeddingService not configured');
    final response = await _dio.post<List<dynamic>>(
      '$baseUrl$endpoint',
      data: {
        'model': model,
        'input': text,
      },
      options: Options(
        headers: {
          'Authorization': 'Bearer $apiKey',
          'Content-Type': 'application/json',
        },
        responseType: ResponseType.json,
      ),
    );
    final data = response.data;
    if (data == null || data.isEmpty) {
      throw FormatException('Empty embedding response');
    }
    final embedding = (data.first as Map<String, dynamic>)['embedding'];
    if (embedding == null) {
      throw FormatException('Missing embedding field in response');
    }
    final vec = (embedding as List).cast<double>();
    _cachedDimension ??= vec.length;
    return _normalize(vec);
  }

  Future<List<List<double>>> embedBatch(
    List<String> texts, {
    int pageSize = 20,
  }) async {
    final results = <List<double>>[];
    for (var i = 0; i < texts.length; i += pageSize) {
      final batch = texts.sublist(i, min(i + pageSize, texts.length));
      final batchResults = await _embedBatchInternal(batch);
      results.addAll(batchResults);
    }
    return results;
  }

  Future<List<List<double>>> _embedBatchInternal(List<String> texts) async {
    if (!isConfigured) throw StateError('EmbeddingService not configured');
    final response = await _dio.post<List<dynamic>>(
      '$baseUrl$endpoint',
      data: {
        'model': model,
        'input': texts,
      },
      options: Options(
        headers: {
          'Authorization': 'Bearer $apiKey',
          'Content-Type': 'application/json',
        },
        responseType: ResponseType.json,
      ),
    );
    final data = response.data;
    if (data == null) {
      throw FormatException('Empty embedding batch response');
    }
    final results = <List<double>>[];
    for (final item in data) {
      final embedding = (item as Map<String, dynamic>)['embedding'];
      if (embedding == null) continue;
      final vec = (embedding as List).cast<double>();
      _cachedDimension ??= vec.length;
      results.add(_normalize(vec));
    }
    return results;
  }

  static List<double> _normalize(List<double> vec) {
    double norm = 0;
    for (final v in vec) {
      norm += v * v;
    }
    norm = sqrt(norm);
    if (norm < 1e-10) return vec;
    return vec.map((v) => v / norm).toList();
  }

  static double dotProduct(List<double> a, List<double> b) {
    double sum = 0;
    final len = min(a.length, b.length);
    for (var i = 0; i < len; i++) {
      sum += a[i] * b[i];
    }
    return sum;
  }

  Future<bool> testConnection() async {
    try {
      await embed('test');
      return true;
    } catch (e) {
      debugPrint('EmbeddingService.testConnection error: $e');
      return false;
    }
  }

  static Future<bool> testConnectionWithConfig({
    required String baseUrl,
    required String apiKey,
    required String model,
    String endpoint = '/v1/embeddings',
  }) async {
    if (apiKey.isEmpty) return false;
    final dio = Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 30),
    ));
    try {
      await dio.post<List<dynamic>>(
        '$baseUrl$endpoint',
        data: {'model': model, 'input': 'test'},
        options: Options(
          headers: {
            'Authorization': 'Bearer $apiKey',
            'Content-Type': 'application/json',
          },
          responseType: ResponseType.json,
        ),
      );
      return true;
    } catch (e) {
      debugPrint('EmbeddingService.testConnectionWithConfig error: $e');
      return false;
    } finally {
      dio.close();
    }
  }
}
