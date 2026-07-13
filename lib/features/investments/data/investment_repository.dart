import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:uuid/uuid.dart';
import 'package:opendur/core/services/firebase_service.dart';
import 'package:opendur/core/services/notification_service.dart';
import 'package:opendur/features/investments/domain/investment_model.dart';

class InvestmentRepository {
  final FirebaseService _firebase;
  final _uuid = const Uuid();

  InvestmentRepository({FirebaseService? firebase})
    : _firebase = firebase ?? FirebaseService.instance;

  String get _uid => _firebase.uid ?? '';

  // ── Streams ───────────────────────────────────────────────────────────────

  Stream<List<InvestmentModel>> watchAll() {
    // No orderBy — compound queries trigger a Firestore Windows threading bug
    // where the C++ SDK delivers callbacks on a non-platform thread, crashing
    // the app. Sort in Dart instead.
    return _firebase
        .investments(_uid)
        .snapshots()
        .map((snap) {
          final items = snap.docs
              .map((d) => InvestmentModel.fromJson({...d.data(), 'id': d.id}))
              .toList();
          items.sort((a, b) => b.purchaseDate.compareTo(a.purchaseDate));
          return items;
        });
  }

  Stream<List<InvestmentModel>> watchInactive() {
    // No orderBy — same Windows threading issue. Filter and sort in Dart.
    return _firebase
        .investments(_uid)
        .where('isActive', isEqualTo: false)
        .snapshots()
        .map((snap) {
          final items = snap.docs
              .map((d) => InvestmentModel.fromJson({...d.data(), 'id': d.id}))
              .toList();
          items.sort((a, b) => (b.updatedAt ?? DateTime(0)).compareTo(a.updatedAt ?? DateTime(0)));
          return items;
        });
  }

  Stream<List<InvestmentModel>> watchByType(AssetType type) {
    return _firebase
        .investments(_uid)
        .where('assetType', isEqualTo: type.name)
        .snapshots()
        .map(
          (snap) => snap.docs
              .map((d) => InvestmentModel.fromJson({...d.data(), 'id': d.id}))
              .toList(),
        );
  }

  // ── CRUD ──────────────────────────────────────────────────────────────────

  Future<String> add(InvestmentModel investment) async {
    final id = _uuid.v4();
    final inv = investment.copyWith(id: id);
    await _firebase.investments(_uid).doc(id).set({
      ...inv.toJson(),
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    // Schedule maturity notification if applicable
    if (inv.assetType.hasMaturityDate && inv.maturityDate != null) {
      await _scheduleMaturityAlerts(inv);
    }
    // Save a portfolio snapshot for history tracking
    await _savePortfolioSnapshot();
    return id;
  }

  Future<void> update(InvestmentModel investment) async {
    await _firebase.investments(_uid).doc(investment.id).update({
      ...investment.toJson(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    // Reschedule maturity notifications
    if (investment.assetType.hasMaturityDate &&
        investment.maturityDate != null) {
      await _scheduleMaturityAlerts(investment);
    }
  }

  Future<void> delete(String investmentId) async {
    await _firebase.investments(_uid).doc(investmentId).delete();
    await NotificationService.instance.cancelInvestmentNotification(
      investmentId,
    );
  }

  /// Mark an investment as inactive (closed/exited) without deleting it.
  /// Keeps history intact.
  Future<void> close(String investmentId, {double? exitValue}) async {
    final updates = <String, dynamic>{
      'isActive': false,
      'closedAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (exitValue != null) {
      updates['currentValue'] = exitValue;
    }
    await _firebase.investments(_uid).doc(investmentId).update(updates);
    await _savePortfolioSnapshot();
  }

  // ── Price updates ─────────────────────────────────────────────────────────

  /// Manually update the current price per unit for equity/fund assets.
  /// Triggers a portfolio snapshot save.
  Future<void> updateUnitPrice(
    String investmentId,
    double newPricePerUnit,
  ) async {
    await _firebase.investments(_uid).doc(investmentId).update({
      'currentPricePerUnit': newPricePerUnit,
      'lastPriceUpdate': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    await _savePortfolioSnapshot();
  }

  /// Update the estimated current value for illiquid assets (Real Estate,
  /// Agribusiness). Called manually by the user.
  Future<void> updateIlliquidValue(
    String investmentId,
    double newValue,
    String? note,
  ) async {
    final updates = <String, dynamic>{
      'currentValue': newValue,
      'lastPriceUpdate': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (note != null && note.isNotEmpty) {
      updates['notes'] = note;
    }
    await _firebase.investments(_uid).doc(investmentId).update(updates);
    await _savePortfolioSnapshot();
  }

  /// Log a dividend or interest payment received.
  Future<void> logDividend(String investmentId, double amount) async {
    final doc = await _firebase.investments(_uid).doc(investmentId).get();
    if (!doc.exists) return;
    final current =
        (doc.data()!['dividendsReceived'] as num?)?.toDouble() ?? 0.0;
    await _firebase.investments(_uid).doc(investmentId).update({
      'dividendsReceived': current + amount,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  // ── USE live price stub ───────────────────────────────────────────────────
  // This is the stub for Uganda Securities Exchange price data.
  // When USE provides a data API, replace the body of this method.
  // For now it uses a hardcoded price map that you update periodically.

  Future<Map<String, double>> fetchUSEPrices() async {
    // ── STUB: Replace with real USE API call when available ──
    // Uganda Securities Exchange listed equities (prices in UGX, May 2026)
    // Source: USE daily price list — update these weekly
    return {
      'MTNUG': 275.0, // MTN Uganda Ltd
      'AIRTU': 108.0, // Airtel Africa plc
      'UMEME': 330.0, // Umeme Ltd
      'DFCU': 980.0, // dfcu Ltd
      'SBU': 26.0, // Stanbic Bank Uganda
      'BATU': 6000.0, // British American Tobacco Uganda
      'NIC': 14.0, // NIC Holdings
      'UCL': 60.0, // Uganda Clays Ltd
    };
    // ── Future real implementation: ──
    // final response = await http.get(
    //   Uri.parse('https://www.use.or.ug/api/prices'),
    // );
    // return parsePrices(response.body);
  }

  /// Syncs live USE prices for all equity investments that have
  /// useLivePricing = true. Call this from the scheduler daily.
  Future<int> syncUSEPrices() async {
    final prices = await fetchUSEPrices();
    final snap = await _firebase
        .investments(_uid)
        .where('useLivePricing', isEqualTo: true)
        .where('isActive', isEqualTo: true)
        .get();

    int updated = 0;
    final batch = FirebaseFirestore.instance.batch();

    for (final doc in snap.docs) {
      final data = doc.data();
      final assetType = data['assetType'] as String?;
      String? ticker;

      // Map asset type to USE ticker
      if (assetType == AssetType.mtnShares.name) ticker = 'MTNUG';
      if (assetType == AssetType.airtelShares.name) ticker = 'AIRTU';

      if (ticker != null && prices.containsKey(ticker)) {
        batch.update(doc.reference, {
          'currentPricePerUnit': prices[ticker],
          'lastPriceUpdate': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
        updated++;
      }
    }

    if (updated > 0) {
      await batch.commit();
      await _savePortfolioSnapshot();
    }
    return updated;
  }

  // ── Portfolio history ─────────────────────────────────────────────────────

  /// Returns monthly portfolio value snapshots for the history chart.
  Future<List<PortfolioSnapshot>> getPortfolioHistory() async {
    final snap = await _firebase.firestore
        .collection('users')
        .doc(_uid)
        .collection('portfolio_snapshots')
        .orderBy('date', descending: false)
        .limit(24) // 24 months
        .get();

    return snap.docs.map((d) {
      final data = d.data();
      final date = (data['date'] as Timestamp).toDate();
      return PortfolioSnapshot(
        date: date,
        totalValue: (data['totalValue'] as num).toDouble(),
        totalCapital: (data['totalCapital'] as num).toDouble(),
      );
    }).toList();
  }

  /// Saves a snapshot of the current portfolio value.
  /// Called after any add/update/close operation.
  Future<void> _savePortfolioSnapshot() async {
    final snap = await _firebase
        .investments(_uid)
        .where('isActive', isEqualTo: true)
        .get();

    double totalValue = 0;
    double totalCapital = 0;

    for (final doc in snap.docs) {
      final inv = InvestmentModel.fromJson({...doc.data(), 'id': doc.id});
      totalValue += inv.computedCurrentValue;
      totalCapital += inv.capitalInvested;
    }

    final snapshotId = DateTime.now().toIso8601String().substring(
      0,
      10,
    ); // YYYY-MM-DD

    await _firebase.firestore
        .collection('users')
        .doc(_uid)
        .collection('portfolio_snapshots')
        .doc(snapshotId)
        .set({
          'date': FieldValue.serverTimestamp(),
          'totalValue': totalValue,
          'totalCapital': totalCapital,
        });
  }

  // ── Sample data seeder ────────────────────────────────────────────────────

  /// Seeds realistic Ugandan investment data for a new user.
  /// Call once from onboarding when user chooses "Use sample data".
  Future<void> seedSampleData() async {
    final existing = await _firebase.investments(_uid).limit(1).get();
    if (existing.docs.isNotEmpty) return; // Don't seed if data exists

    final batch = FirebaseFirestore.instance.batch();
    for (final inv in ugandaSampleInvestments) {
      final ref = _firebase.investments(_uid).doc(inv.id);
      batch.set(ref, {
        ...inv.toJson(),
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
    await batch.commit();
    await _savePortfolioSnapshot();
  }

  // ── Maturity alerts ───────────────────────────────────────────────────────

  Future<void> _scheduleMaturityAlerts(InvestmentModel inv) async {
    if (inv.maturityDate == null) return;
    final notif = NotificationService.instance;
    // Alert at 30, 14, and 3 days before maturity
    for (final daysBefore in [30, 14, 3]) {
      final alertDate = inv.maturityDate!.subtract(Duration(days: daysBefore));
      if (alertDate.isAfter(DateTime.now())) {
        await notif.scheduleMaturityReminder(
          investmentId: '${inv.id}_$daysBefore',
          investmentName: inv.name,
          currentValue: inv.computedCurrentValue,
          maturityDate: inv.maturityDate!,
          notifyAt: alertDate,
          daysLeft: daysBefore,
        );
      }
    }
  }
}

class PortfolioSnapshot {
  final DateTime date;
  final double totalValue;
  final double totalCapital;

  const PortfolioSnapshot({
    required this.date,
    required this.totalValue,
    required this.totalCapital,
  });
}
