/// Which live broker accounts are configured on the backend.
class LiveAccountsStatus {
  final bool trading212;
  final bool exness;

  const LiveAccountsStatus({required this.trading212, required this.exness});

  factory LiveAccountsStatus.fromJson(Map<String, dynamic> json) =>
      LiveAccountsStatus(
        trading212: json['trading212'] as bool? ?? false,
        exness: json['exness'] as bool? ?? false,
      );

  bool get any => trading212 || exness;
}

/// A single open position inside a Trading212 Invest/ISA account.
class Trading212Position {
  final String ticker;
  final String name;
  final double quantity;
  final double avgPrice;
  final double currentPrice;
  final double currentValue;
  final double unrealizedPl;
  final String currency;

  const Trading212Position({
    required this.ticker,
    required this.name,
    required this.quantity,
    required this.avgPrice,
    required this.currentPrice,
    required this.currentValue,
    required this.unrealizedPl,
    required this.currency,
  });

  factory Trading212Position.fromJson(Map<String, dynamic> json) =>
      Trading212Position(
        ticker: json['ticker'] as String? ?? '?',
        name: json['name'] as String? ?? '?',
        quantity: (json['quantity'] as num?)?.toDouble() ?? 0,
        avgPrice: (json['avg_price'] as num?)?.toDouble() ?? 0,
        currentPrice: (json['current_price'] as num?)?.toDouble() ?? 0,
        currentValue: (json['current_value'] as num?)?.toDouble() ?? 0,
        unrealizedPl: (json['unrealized_pl'] as num?)?.toDouble() ?? 0,
        currency: json['currency'] as String? ?? 'USD',
      );
}

/// Live Trading212 Invest/ISA account snapshot.
class Trading212Account {
  final String currency;
  final double totalValue;
  final double cashAvailable;
  final double cashReserved;
  final double investedCurrentValue;
  final double unrealizedPl;
  final double realizedPl;
  final List<Trading212Position> positions;
  final DateTime updatedAt;

  const Trading212Account({
    required this.currency,
    required this.totalValue,
    required this.cashAvailable,
    required this.cashReserved,
    required this.investedCurrentValue,
    required this.unrealizedPl,
    required this.realizedPl,
    required this.positions,
    required this.updatedAt,
  });

  factory Trading212Account.fromJson(Map<String, dynamic> json) =>
      Trading212Account(
        currency: json['currency'] as String? ?? 'USD',
        totalValue: (json['total_value'] as num?)?.toDouble() ?? 0,
        cashAvailable: (json['cash_available'] as num?)?.toDouble() ?? 0,
        cashReserved: (json['cash_reserved'] as num?)?.toDouble() ?? 0,
        investedCurrentValue:
            (json['invested_current_value'] as num?)?.toDouble() ?? 0,
        unrealizedPl: (json['unrealized_pl'] as num?)?.toDouble() ?? 0,
        realizedPl: (json['realized_pl'] as num?)?.toDouble() ?? 0,
        positions: (json['positions'] as List<dynamic>? ?? [])
            .map((p) => Trading212Position.fromJson(p as Map<String, dynamic>))
            .toList(),
        updatedAt:
            DateTime.tryParse(json['updated_at'] as String? ?? '') ??
            DateTime.now(),
      );
}

/// Live Exness MT5 account snapshot (read via a local terminal).
class ExnessAccount {
  final String brokerName;
  final String currency;
  final double balance;
  final double equity;
  final double margin;
  final double freeMargin;
  final double marginLevel;
  final int leverage;
  final int? login;
  final String? server;
  final double profit;
  final DateTime updatedAt;

  const ExnessAccount({
    required this.brokerName,
    required this.currency,
    required this.balance,
    required this.equity,
    required this.margin,
    required this.freeMargin,
    required this.marginLevel,
    required this.leverage,
    required this.login,
    required this.server,
    required this.profit,
    required this.updatedAt,
  });

  factory ExnessAccount.fromJson(Map<String, dynamic> json) => ExnessAccount(
    brokerName: json['broker_name'] as String? ?? 'Exness',
    currency: json['currency'] as String? ?? 'USD',
    balance: (json['balance'] as num?)?.toDouble() ?? 0,
    equity: (json['equity'] as num?)?.toDouble() ?? 0,
    margin: (json['margin'] as num?)?.toDouble() ?? 0,
    freeMargin: (json['free_margin'] as num?)?.toDouble() ?? 0,
    marginLevel: (json['margin_level'] as num?)?.toDouble() ?? 0,
    leverage: (json['leverage'] as num?)?.toInt() ?? 0,
    login: (json['login'] as num?)?.toInt(),
    server: json['server'] as String?,
    profit: (json['profit'] as num?)?.toDouble() ?? 0,
    updatedAt:
        DateTime.tryParse(json['updated_at'] as String? ?? '') ??
        DateTime.now(),
  );
}
