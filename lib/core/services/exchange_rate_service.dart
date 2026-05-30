import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:opendur/core/services/api_service.dart';

class ExchangeRateService {
  static const _directUrl = 'https://open.er-api.com/v6/latest/USD';

  // Previous rates for trend computation — persists for the app session.
  static Map<String, double>? _prev;

  static Future<Map<String, dynamic>> fetchRates() async {
    try {
      final resp = await ApiService.instance.get<Map<String, dynamic>>('/rates');
      final data = resp.data;
      if (data != null && data.containsKey('usd_to_ugx')) {
        return _withTrend(data);
      }
    } catch (e) {
      debugPrint('ExchangeRateService: backend unreachable — $e');
    }
    return _withTrend(await _fetchDirect());
  }

  static Map<String, dynamic> _withTrend(Map<String, dynamic> data) {
    final usd = _toDouble(data['usd_to_ugx']);
    final jpy = _toDouble(data['jpy_to_ugx']);

    String usdTrend = 'flat';
    String jpyTrend = 'flat';

    if (_prev != null) {
      final prevUsd = _prev!['usd_to_ugx'];
      final prevJpy = _prev!['jpy_to_ugx'];
      if (prevUsd != null && usd != null) {
        // UGX up = fewer UGX per USD = rate went down → green
        usdTrend = usd < prevUsd ? 'up' : usd > prevUsd ? 'down' : 'flat';
      }
      if (prevJpy != null && jpy != null) {
        jpyTrend = jpy < prevJpy ? 'up' : jpy > prevJpy ? 'down' : 'flat';
      }
    }

    _prev = <String, double>{
      if (usd != null) 'usd_to_ugx': usd,
      if (jpy != null) 'jpy_to_ugx': jpy,
    };

    return {
      ...data,
      'usd_ugx_trend': usdTrend,
      'jpy_ugx_trend': jpyTrend,
    };
  }

  static double? _toDouble(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    return double.tryParse('$v');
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

/// EUR/USD intraday data fetched from Yahoo Finance.
class EurUsdData {
  final List<double> closes;
  final double current;
  final double bid;
  final double ask;

  const EurUsdData({
    required this.closes,
    required this.current,
    required this.bid,
    required this.ask,
  });
}

class EurUsdChartService {
  static const _url =
      'https://query1.finance.yahoo.com/v8/finance/chart/EURUSD=X'
      '?interval=5m&range=1d&includePrePost=false';

  static const _headers = {
    'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
    'Accept': 'application/json',
  };

  static Future<EurUsdData> fetch() async {
    final dio = Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 10),
      headers: _headers,
    ));
    try {
      final resp = await dio.get(_url);
      final result = (resp.data['chart']['result'] as List).first as Map;
      final meta = result['meta'] as Map;
      final rawCloses =
          (result['indicators']['quote'] as List).first['close'] as List;

      // Filter nulls and take last 40 candles for the sparkline
      final closes = rawCloses
          .whereType<num>()
          .map((v) => v.toDouble())
          .toList();
      final last40 = closes.length > 40 ? closes.sublist(closes.length - 40) : closes;

      final current = (meta['regularMarketPrice'] as num).toDouble();
      final bid = meta.containsKey('bid')
          ? (meta['bid'] as num).toDouble()
          : current - 0.00015;
      final ask = meta.containsKey('ask')
          ? (meta['ask'] as num).toDouble()
          : current + 0.00015;

      return EurUsdData(closes: last40, current: current, bid: bid, ask: ask);
    } finally {
      dio.close();
    }
  }
}
