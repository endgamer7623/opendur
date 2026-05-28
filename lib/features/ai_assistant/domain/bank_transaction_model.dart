class BankTransactionModel {
  final String id;
  final DateTime date;
  final String description;

  /// Negative = debit (money out), positive = credit (money in).
  final double amount;
  final String category;
  final String? reference;
  final double? runningBalance;

  const BankTransactionModel({
    required this.id,
    required this.date,
    required this.description,
    required this.amount,
    required this.category,
    this.reference,
    this.runningBalance,
  });

  bool get isDebit => amount < 0;
  bool get isCredit => amount > 0;

  Map<String, dynamic> toJson() => {
        'date': '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
        'description': description,
        'amount': amount,
        'category': category,
        if (reference != null && reference!.isNotEmpty) 'ref': reference,
      };
}
