import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:opendur/core/services/api_service.dart';

/// Fetches forex rates.
/// Primary source: backend /api/v1/rates (DFCU Bank Uganda with automatic fallback).
/// Secondary: direct call to open.er-api.com if backend is unreachable.
class ExchangeRateService {
  static const _directUrl = 'https://open.er-api.com/v6/latest/USD';

  static Future<Map<String, dynamic>> fetchRates() async {
    // Try backend rates endpoint first (DFCU Bank Uganda + fallback inside backend)
    try {
      final resp = await ApiService.instance.get<Map<String, dynamic>>('/rates');
      final data = resp.data;
      if (data != null && data.containsKey('usd_to_ugx')) {
        return data;
      }
    } catch (e) {
      debugPrint('ExchangeRateService: backend unreachable — $e');
    }

    // Direct fallback to open.er-api.com
    return _fetchDirect();
  }

  static Future<Map<String, dynamic>> _fetchDirect() async {
    final dio = Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 10),
    ));
    try {
      final resp = await dio.get(_directUrl);
      final data = resp.data as Map<String, dynamic>;
      if (data['result'] != 'success') throw Exception('exchange-rate API error');

      final r = data['rates'] as Map<String, dynamic>;
      final double ugx = (r['UGX'] as num).toDouble();
      final double eur = (r['EUR'] as num).toDouble();
      final double jpy = (r['JPY'] as num).toDouble();

      return {
        'usd_to_ugx': ugx,
        'eur_to_ugx': ugx / eur,
        'jpy_to_ugx': ugx / jpy,
        'eur_to_usd': 1.0 / eur,
        'jpy_to_usd': 1.0 / jpy,
        'ugx_to_usd': 1.0 / ugx,
        'updated_utc': data['time_last_update_utc'] ?? '',
        'source': 'open.er-api.com',
      };
    } catch (e) {
      debugPrint('ExchangeRateService: direct fallback failed — $e');
      rethrow;
    } finally {
      dio.close();
    }
  }
}
