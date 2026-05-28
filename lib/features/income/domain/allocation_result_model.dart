enum AllocationStatus { ok, underfunded, emergencyMode, allBillsClear, surplus }

extension AllocationStatusX on AllocationStatus {
  String get label => const {
    AllocationStatus.ok: 'OK',
    AllocationStatus.underfunded: 'Underfunded',
    AllocationStatus.emergencyMode: 'Emergency Mode',
    AllocationStatus.allBillsClear: 'Bills Clear',
    AllocationStatus.surplus: 'Surplus',
  }[this]!;

  bool get hasWarning =>
      this == AllocationStatus.underfunded ||
      this == AllocationStatus.emergencyMode;

  static AllocationStatus fromString(String s) => switch (s) {
    'underfunded'     => AllocationStatus.underfunded,
    'emergency_mode'  => AllocationStatus.emergencyMode,
    'all_bills_clear' => AllocationStatus.allBillsClear,
    'surplus'         => AllocationStatus.surplus,
    _                 => AllocationStatus.ok,
  };
}

class BillAllocationDetail {
  final String billId;
  final String billName;
  final double amountAdded;
  final double newTotal;
  final double billAmount;
  final double progressPct;
  final bool isFullyFunded;
  final String reason;

  const BillAllocationDetail({
    required this.billId,
    required this.billName,
    required this.amountAdded,
    required this.newTotal,
    required this.billAmount,
    required this.progressPct,
    required this.isFullyFunded,
    this.reason = '',
  });

  factory BillAllocationDetail.fromJson(Map<String, dynamic> j) =>
      BillAllocationDetail(
        billId: j['bill_id'] as String,
        billName: j['bill_name'] as String,
        amountAdded: (j['amount_added'] as num).toDouble(),
        newTotal: (j['new_total'] as num).toDouble(),
        billAmount: (j['bill_amount'] as num).toDouble(),
        progressPct: (j['progress_pct'] as num).toDouble(),
        isFullyFunded: j['is_fully_funded'] as bool,
        reason: j['reason'] as String? ?? '',
      );
}

class SavingsAllocationDetail {
  final String containerId;
  final String containerName;
  final double amountAdded;
  final double newTotal;
  final double target;
  final double progressPct;
  final String reason;

  const SavingsAllocationDetail({
    required this.containerId,
    required this.containerName,
    required this.amountAdded,
    required this.newTotal,
    required this.target,
    required this.progressPct,
    this.reason = '',
  });

  factory SavingsAllocationDetail.fromJson(Map<String, dynamic> j) =>
      SavingsAllocationDetail(
        containerId: j['container_id'] as String,
        containerName: j['container_name'] as String,
        amountAdded: (j['amount_added'] as num).toDouble(),
        newTotal: (j['new_total'] as num).toDouble(),
        target: (j['target'] as num).toDouble(),
        progressPct: (j['progress_pct'] as num).toDouble(),
        reason: j['reason'] as String? ?? '',
      );
}

class InvestmentSuggestionDetail {
  final String assetId;
  final String assetName;
  final String assetType;
  final double amountSuggested;
  final String action; // "add_to_buffer" | "top_up" | "cashflow_injection"
  final double newBuffer;
  final String message;
  final String reason;
  final String userActionRequired;

  const InvestmentSuggestionDetail({
    required this.assetId,
    required this.assetName,
    required this.assetType,
    required this.amountSuggested,
    required this.action,
    required this.newBuffer,
    required this.message,
    this.reason = '',
    this.userActionRequired = '',
  });

  factory InvestmentSuggestionDetail.fromJson(Map<String, dynamic> j) =>
      InvestmentSuggestionDetail(
        assetId: j['asset_id'] as String,
        assetName: j['asset_name'] as String,
        assetType: j['asset_type'] as String,
        amountSuggested: (j['amount_suggested'] as num).toDouble(),
        action: j['action'] as String,
        newBuffer: (j['new_buffer'] as num).toDouble(),
        message: j['message'] as String? ?? '',
        reason: j['reason'] as String? ?? '',
        userActionRequired: j['user_action_required'] as String? ?? '',
      );
}

class AllocationResultModel {
  final String allocationId;
  final double totalIncome;
  final String currency;
  final double billsAllocated;
  final List<BillAllocationDetail> billsAllocations;
  final double reserveAdded;
  final double newReserveTotal;
  final double savingsAllocated;
  final List<SavingsAllocationDetail> savingsAllocations;
  final double investmentsAllocated;
  final List<InvestmentSuggestionDetail> investmentSuggestions;
  final double unallocated;
  final AllocationStatus status;
  final List<String> warnings;
  final String aiMessage;
  final String engineVersion;
  // LLM-specific fields (empty string when using rules engine)
  final String reasoning;
  final String modelUsed;

  const AllocationResultModel({
    this.allocationId = '',
    required this.totalIncome,
    this.currency = 'UGX',
    required this.billsAllocated,
    this.billsAllocations = const [],
    this.reserveAdded = 0.0,
    this.newReserveTotal = 0.0,
    required this.savingsAllocated,
    this.savingsAllocations = const [],
    required this.investmentsAllocated,
    this.investmentSuggestions = const [],
    this.unallocated = 0.0,
    this.status = AllocationStatus.ok,
    this.warnings = const [],
    this.aiMessage = '',
    this.engineVersion = '2.0',
    this.reasoning = '',
    this.modelUsed = '',
  });

  double get billsPct =>
      totalIncome > 0 ? (billsAllocated / totalIncome) * 100 : 0;
  double get savingsPct =>
      totalIncome > 0 ? (savingsAllocated / totalIncome) * 100 : 0;
  double get investmentsPct =>
      totalIncome > 0 ? (investmentsAllocated / totalIncome) * 100 : 0;
  double get unallocatedPct =>
      totalIncome > 0 ? (unallocated / totalIncome) * 100 : 0;

  factory AllocationResultModel.fromJson(Map<String, dynamic> j) =>
      AllocationResultModel(
        allocationId: j['alloc_id'] as String? ?? '',
        totalIncome: (j['total_income'] as num).toDouble(),
        currency: j['currency'] as String? ?? 'UGX',
        billsAllocated: (j['bills_allocated'] as num).toDouble(),
        billsAllocations: (j['bills_allocations'] as List<dynamic>? ?? [])
            .map((e) => BillAllocationDetail.fromJson(e as Map<String, dynamic>))
            .toList(),
        reserveAdded: (j['reserve_added'] as num? ?? 0).toDouble(),
        newReserveTotal: (j['new_reserve_total'] as num? ?? 0).toDouble(),
        savingsAllocated: (j['savings_allocated'] as num).toDouble(),
        savingsAllocations: (j['savings_allocations'] as List<dynamic>? ?? [])
            .map((e) =>
                SavingsAllocationDetail.fromJson(e as Map<String, dynamic>))
            .toList(),
        investmentsAllocated: (j['investments_allocated'] as num).toDouble(),
        investmentSuggestions:
            (j['investment_suggestions'] as List<dynamic>? ?? [])
                .map((e) => InvestmentSuggestionDetail.fromJson(
                    e as Map<String, dynamic>))
                .toList(),
        unallocated: (j['unallocated'] as num? ?? 0).toDouble(),
        status: AllocationStatusX.fromString(j['status'] as String? ?? 'ok'),
        warnings: (j['warnings'] as List<dynamic>? ?? [])
            .map((e) => e as String)
            .toList(),
        aiMessage: j['ai_message'] as String? ?? '',
        engineVersion: j['engine_version'] as String? ?? '2.0',
        reasoning: j['reasoning'] as String? ?? '',
        modelUsed: j['model_used'] as String? ?? '',
      );
}

AllocationResultModel get mockAllocationResult => AllocationResultModel(
      totalIncome: 2000000,
      currency: 'UGX',
      billsAllocated: 800000,
      billsAllocations: [
        const BillAllocationDetail(
          billId: 'b1',
          billName: 'Rent',
          amountAdded: 200000,
          newTotal: 500000,
          billAmount: 700000,
          progressPct: 71.4,
          isFullyFunded: false,
        ),
        const BillAllocationDetail(
          billId: 'b2',
          billName: 'Internet',
          amountAdded: 400000,
          newTotal: 120000,
          billAmount: 120000,
          progressPct: 100,
          isFullyFunded: true,
        ),
        const BillAllocationDetail(
          billId: 'b3',
          billName: 'Car Loan',
          amountAdded: 200000,
          newTotal: 200000,
          billAmount: 350000,
          progressPct: 57.1,
          isFullyFunded: false,
        ),
      ],
      reserveAdded: 50000,
      newReserveTotal: 50000,
      savingsAllocated: 400000,
      savingsAllocations: [
        const SavingsAllocationDetail(
          containerId: 'emergency',
          containerName: 'Emergency Fund',
          amountAdded: 250000,
          newTotal: 250000,
          target: 900000,
          progressPct: 27.8,
        ),
        const SavingsAllocationDetail(
          containerId: 'general',
          containerName: 'General Savings',
          amountAdded: 150000,
          newTotal: 150000,
          target: 0,
          progressPct: 0,
        ),
      ],
      investmentsAllocated: 600000,
      investmentSuggestions: [
        const InvestmentSuggestionDetail(
          assetId: 'inv1',
          assetName: 'Treasury Bills',
          assetType: 'treasuryBills',
          amountSuggested: 400000,
          action: 'add_to_buffer',
          newBuffer: 400000,
          message: 'UGX 400,000 added to Treasury Bills purchase buffer.',
        ),
        const InvestmentSuggestionDetail(
          assetId: 'inv2',
          assetName: 'MTN Shares',
          assetType: 'mtnShares',
          amountSuggested: 200000,
          action: 'top_up',
          newBuffer: 0,
          message: 'Suggested top-up: UGX 200,000 → MTN Shares',
        ),
      ],
      unallocated: 200000,
      status: AllocationStatus.ok,
      warnings: [],
      aiMessage:
          'UGX 2,000,000 split: UGX 800,000 toward bills, UGX 400,000 to savings, UGX 600,000 to investments.',
      engineVersion: '2.0',
    );
