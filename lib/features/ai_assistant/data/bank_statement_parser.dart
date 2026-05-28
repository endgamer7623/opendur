import 'dart:math';

import 'package:opendur/features/ai_assistant/domain/bank_transaction_model.dart';

/// Parses CSV/text bank statements from ANY layout.
///
/// Strategy:
///   1. Detect whether the first row is a header (no parseable dates, mostly text).
///   2. If header exists, score each column with keyword hints AND data-type analysis.
///   3. If no header (or keyword hints don't resolve), use pure data-type analysis on
///      a sample of rows — whichever column is mostly dates = date col, etc.
///   4. Never hard-code "col 0 is date, col 1 is description".
class BankStatementParser {
  static List<BankTransactionModel> parse(String csv) {
    final lines = csv
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split('\n')
        .where((l) => l.trim().isNotEmpty)
        .toList();

    if (lines.isEmpty) return [];

    final allRows = lines.map(_splitCsv).toList();
    final firstRow = allRows.first;

    final isHeader = _looksLikeHeader(firstRow);
    final dataRows = isHeader ? allRows.skip(1).toList() : allRows;
    if (dataRows.isEmpty) return [];

    // Keyword hints from header (optional)
    final hintMap = isHeader ? _keywordHints(firstRow) : null;

    // Data-type analysis on a sample
    final sample = dataRows.take(30).toList();
    final colMap = _detectColumns(sample, hintMap);
    if (colMap == null) return [];

    final results = <BankTransactionModel>[];
    for (var i = 0; i < dataRows.length; i++) {
      final txn = _parseRow(dataRows[i], colMap, i);
      if (txn != null) results.add(txn);
    }

    results.sort((a, b) => b.date.compareTo(a.date));
    return results;
  }

  // ── Header detection ────────────────────────────────────────────────────────

  static bool _looksLikeHeader(List<String> row) {
    final hasDate = row.any((c) => _parseDate(c.trim()) != null);
    if (hasDate) return false; // data row — dates in it

    final numCount = row.where((c) {
      final v = c.trim();
      if (v.isEmpty) return false;
      final n = _parseAmount(v);
      return n != null && n.abs() > 0;
    }).length;

    final textCount = row.where(
        (c) => RegExp(r'[A-Za-z]{3,}', caseSensitive: false).hasMatch(c)).length;

    return numCount <= 1 && textCount >= 2;
  }

  // ── Keyword hints (from header row) — produces partial map ─────────────────

  static _HintMap? _keywordHints(List<String> headers) {
    int? dateIdx, descIdx, refIdx, debitIdx, creditIdx, amountIdx, balanceIdx;

    for (var i = 0; i < headers.length; i++) {
      final h = headers[i].toLowerCase().replaceAll(RegExp(r'[_\-\s]+'), ' ').trim();
      if (_has(h, ['date', 'txn date', 'value date', 'posting date', 'trans date',
                    'transaction date', 'entry date', 'process date'])) {
        dateIdx ??= i;
      } else if (_has(h, ['narrative', 'particular', 'description', 'detail',
                           'explanation', 'remark', 'memo', 'transaction detail',
                           'details', 'payment detail', 'beneficiary', 'payee',
                           'purpose', 'remarks', 'note'])) {
        descIdx ??= i;
      } else if (_has(h, ['reference', 'ref no', 'cheque', 'doc no', 'ref',
                           'tran ref', 'chq no', 'instrument', 'trans ref'])) {
        refIdx ??= i;
      } else if (_has(h, ['debit', 'withdrawal', 'dr', 'paid out', 'deductions',
                           'withdraw', 'debit amount', 'amount debited', 'out'])) {
        debitIdx ??= i;
      } else if (_has(h, ['credit', 'deposit', 'cr', 'paid in', 'additions',
                           'amount credited', 'in', 'lodgement'])) {
        creditIdx ??= i;
      } else if (h == 'amount' || h == 'amt' || h == 'transaction amount'
                 || h == 'tran amount') {
        amountIdx ??= i;
      } else if (_has(h, ['balance', 'running balance', 'bal', 'closing balance',
                           'ledger balance', 'available balance', 'book balance'])) {
        balanceIdx ??= i;
      }
    }

    if (dateIdx == null && debitIdx == null && creditIdx == null && amountIdx == null) {
      return null; // No useful hints found
    }

    return _HintMap(
      date: dateIdx,
      desc: descIdx,
      ref: refIdx,
      debit: debitIdx,
      credit: creditIdx,
      amount: amountIdx,
      balance: balanceIdx,
    );
  }

  // ── Data-driven column detection ────────────────────────────────────────────

  static _ColMap? _detectColumns(List<List<String>> sample, _HintMap? hints) {
    if (sample.isEmpty) return null;
    final numCols = sample.map((r) => r.length).fold(0, max);
    if (numCols < 2) return null;

    // Tally each column's cell types
    final dateCnt = List.filled(numCols, 0);
    final numCnt = List.filled(numCols, 0);
    final textCnt = List.filled(numCols, 0);
    final emptyCnt = List.filled(numCols, 0);
    final numVals = List.generate(numCols, (_) => <double>[]);

    for (final row in sample) {
      for (var i = 0; i < numCols; i++) {
        final cell = i < row.length ? row[i].trim() : '';
        if (cell.isEmpty) { emptyCnt[i]++; continue; }

        final d = _parseDate(cell);
        if (d != null) {
          dateCnt[i]++;
        } else {
          final a = _parseAmount(cell);
          if (a != null && a.abs() > 0) {
            numCnt[i]++;
            numVals[i].add(a.abs());
          }
          if (RegExp(r'[A-Za-z]{2,}').hasMatch(cell)) textCnt[i]++;
        }
      }
    }

    final total = sample.length;

    // ── Date column ──────────────────────────────────────────────────────────
    int? dateIdx = hints?.date;
    if (dateIdx == null) {
      var best = 0;
      for (var i = 0; i < numCols; i++) {
        if (dateCnt[i] > best && dateCnt[i] >= total * 0.25) {
          best = dateCnt[i];
          dateIdx = i;
        }
      }
    }
    if (dateIdx == null) return null;

    // ── Amount columns ───────────────────────────────────────────────────────
    // Collect candidate amount columns (numeric, reasonably populated)
    final amtCandidates = <int>[];
    for (var i = 0; i < numCols; i++) {
      if (i == dateIdx) continue;
      final nonEmpty = total - emptyCnt[i];
      if (nonEmpty > 0 && numCnt[i] >= nonEmpty * 0.25) {
        amtCandidates.add(i);
      }
    }
    if (amtCandidates.isEmpty) return null;

    // ── Description column ───────────────────────────────────────────────────
    int? descIdx = hints?.desc;
    if (descIdx == null) {
      var best = 0;
      for (var i = 0; i < numCols; i++) {
        if (i == dateIdx) continue;
        if (amtCandidates.contains(i)) continue;
        if (textCnt[i] > best) {
          best = textCnt[i];
          descIdx = i;
        }
      }
      // Fallback: pick the text-richest non-date column even if it's in amtCandidates
      if (descIdx == null) {
        var bestText = 0;
        for (var i = 0; i < numCols; i++) {
          if (i == dateIdx) continue;
          if (textCnt[i] > bestText) {
            bestText = textCnt[i];
            descIdx = i;
          }
        }
      }
    }
    descIdx ??= dateIdx == 0 ? 1 : 0;

    // ── Resolve which amount columns are debit / credit / amount / balance ───
    int? debitIdx = hints?.debit;
    int? creditIdx = hints?.credit;
    int? amountIdx = hints?.amount;
    int? balanceIdx = hints?.balance;

    final unassigned = amtCandidates.where((i) {
      return i != debitIdx && i != creditIdx && i != amountIdx && i != balanceIdx;
    }).toList();

    if (debitIdx == null && creditIdx == null && amountIdx == null && balanceIdx == null) {
      // Nothing hinted — use data patterns
      _resolveAmountCols(
        candidates: amtCandidates,
        numVals: numVals,
        emptyCnt: emptyCnt,
        total: total,
        outDebit: (v) => debitIdx = v,
        outCredit: (v) => creditIdx = v,
        outAmount: (v) => amountIdx = v,
        outBalance: (v) => balanceIdx = v,
      );
    } else if (unassigned.isNotEmpty) {
      // Partial hints: assign remaining unassigned as balance (if not already set)
      if (balanceIdx == null && unassigned.isNotEmpty) {
        // Balance = largest average amount among unassigned
        var maxAvg = -1.0;
        for (final i in unassigned) {
          final vals = numVals[i];
          if (vals.isEmpty) continue;
          final avg = vals.reduce((a, b) => a + b) / vals.length;
          if (avg > maxAvg) { maxAvg = avg; balanceIdx = i; }
        }
      }
    }

    return _ColMap(
      date: dateIdx,
      desc: descIdx,
      ref: hints?.ref,
      debit: debitIdx,
      credit: creditIdx,
      amount: amountIdx,
      balance: balanceIdx,
    );
  }

  /// Assigns amount column roles purely from data:
  ///   - sparse columns (many empties) → debit + credit pair
  ///   - single column → signed amount
  ///   - multiple non-sparse → largest-avg is balance, rest are transactions
  static void _resolveAmountCols({
    required List<int> candidates,
    required List<List<double>> numVals,
    required List<int> emptyCnt,
    required int total,
    required void Function(int) outDebit,
    required void Function(int) outCredit,
    required void Function(int) outAmount,
    required void Function(int?) outBalance,
  }) {
    if (candidates.isEmpty) return;

    if (candidates.length == 1) {
      outAmount(candidates[0]);
      return;
    }

    // Check if any pair of columns is "sparse" (each row has a value in at most one)
    // That's the debit/credit split pattern.
    final sparsity = candidates.map((i) => emptyCnt[i] / total).toList();
    final sparseIdxs = <int>[];
    final denseIdxs = <int>[];
    for (var k = 0; k < candidates.length; k++) {
      if (sparsity[k] > 0.3) {
        sparseIdxs.add(candidates[k]);
      } else {
        denseIdxs.add(candidates[k]);
      }
    }

    if (sparseIdxs.length >= 2) {
      // Two sparse columns → debit + credit (smaller avg = debit, larger avg = credit)
      final avgs = sparseIdxs.map((i) {
        final v = numVals[i];
        return v.isEmpty ? 0.0 : v.reduce((a, b) => a + b) / v.length;
      }).toList();
      final smallerIdx = avgs[0] <= avgs[1] ? 0 : 1;
      outDebit(sparseIdxs[smallerIdx]);
      outCredit(sparseIdxs[1 - smallerIdx]);

      // Remaining dense = balance
      if (denseIdxs.isNotEmpty) {
        var maxAvg = -1.0;
        int? balIdx;
        for (final i in denseIdxs) {
          final v = numVals[i];
          final avg = v.isEmpty ? 0.0 : v.reduce((a, b) => a + b) / v.length;
          if (avg > maxAvg) { maxAvg = avg; balIdx = i; }
        }
        outBalance(balIdx);
      }
      return;
    }

    // No sparse pair — pick the largest-avg as balance, smallest as the transaction amount
    var maxAvg = -1.0;
    int? balanceCol;
    for (final i in candidates) {
      final v = numVals[i];
      final avg = v.isEmpty ? 0.0 : v.reduce((a, b) => a + b) / v.length;
      if (avg > maxAvg) { maxAvg = avg; balanceCol = i; }
    }
    outBalance(balanceCol);
    final remaining = candidates.where((i) => i != balanceCol).toList();
    if (remaining.length == 1) {
      outAmount(remaining[0]);
    } else if (remaining.length >= 2) {
      outDebit(remaining[0]);
      outCredit(remaining[1]);
    }
  }

  // ── Row parser ──────────────────────────────────────────────────────────────

  static BankTransactionModel? _parseRow(List<String> cols, _ColMap map, int idx) {
    if (cols.length <= map.date) return null;

    final date = _parseDate(cols[map.date]);
    if (date == null) return null;

    // Description: prefer dedicated desc col, fall back to scanning for text
    String desc = _col(cols, map.desc) ?? '';
    if (desc.isEmpty && map.ref != null) desc = _col(cols, map.ref) ?? '';
    if (desc.isEmpty) {
      // Scan all cols for a text-like cell
      for (var i = 0; i < cols.length; i++) {
        if (i == map.date || i == map.debit || i == map.credit ||
            i == map.amount || i == map.balance) continue;
        final v = cols[i].trim();
        if (v.isNotEmpty && RegExp(r'[A-Za-z]').hasMatch(v)) {
          desc = v;
          break;
        }
      }
    }
    if (desc.isEmpty) desc = 'Unknown';

    double? amount;
    if (map.debit != null || map.credit != null) {
      final debit = _parseAmount(_col(cols, map.debit) ?? '');
      final credit = _parseAmount(_col(cols, map.credit) ?? '');
      if (debit != null && debit > 0) {
        amount = -debit;
      } else if (credit != null && credit > 0) {
        amount = credit;
      }
    } else if (map.amount != null) {
      amount = _parseAmount(_col(cols, map.amount) ?? '');
    }

    if (amount == null || amount == 0) return null;

    return BankTransactionModel(
      id: 'txn_$idx',
      date: date,
      description: desc,
      amount: amount,
      category: _categorize(desc),
      reference: _col(cols, map.ref),
      runningBalance: _parseAmount(_col(cols, map.balance) ?? ''),
    );
  }

  // ── Auto-categorization ────────────────────────────────────────────────────

  // Public so PdfBankStatementParser can reuse it without duplicating.
  static String categorize(String description) => _categorize(description);

  static String _categorize(String description) {
    final d = description.toLowerCase();

    if (_has(d, ['salary', 'payroll', 'wage', 'remuneration', 'staff pay',
                  'monthly pay', 'basic pay', 'net pay'])) return 'Income';
    if (_has(d, ['rent', 'landlord', 'lease', 'house rent', 'apartment'])) return 'Housing';
    if (_has(d, ['grocery', 'supermarket', 'food', 'restaurant', 'cafe', 'eatery',
                  'chicken', 'pizza', 'canteen', 'nakumatt', 'carrefour', 'shoprite',
                  'quality super', 'food4less', 'market', 'butchery', 'bakery',
                  'rolex', 'mandazi', 'katogo'])) return 'Food & Dining';
    if (_has(d, ['electricity', 'umeme', 'nwsc', 'water bill', 'internet', 'wifi',
                  'mtn data', 'airtel data', 'broadband', 'utl', 'power bill',
                  'dstv', 'gotv', 'multichoice', 'tv sub'])) return 'Utilities & Bills';
    if (_has(d, ['netflix', 'spotify', 'youtube premium', 'amazon prime',
                  'canva', 'adobe', 'microsoft sub', 'apple sub'])) return 'Subscriptions';
    if (_has(d, ['fuel', 'petrol', 'diesel', 'total energies', 'rubis', 'shell',
                  'uber', 'bolt', 'boda', 'taxi', 'special hire', 'bus ticket',
                  'transport', 'matatu', 'tuk tuk'])) return 'Transport';
    if (_has(d, ['loan', 'repayment', 'bank charge', 'service fee',
                  'interest charge', 'overdraft', 'credit card', 'installment',
                  'bank fee', 'charge'])) return 'Banking & Loans';
    if (_has(d, ['hospital', 'clinic', 'pharmacy', 'medical', 'health', 'doctor',
                  'lab test', 'dental', 'mulago', 'aga khan', 'case medical',
                  'nakasero hospital', 'norvik', 'surgery', 'prescription'])) return 'Healthcare';
    if (_has(d, ['school fees', 'tuition', 'university', 'college', 'fees payment',
                  'education', 'stationery', 'scholastic'])) return 'Education';
    if (_has(d, ['airtel money', 'mtn momo', 'mobile money', 'momo', 'send money',
                  'transfer to', 'airtel payment', 'send cash', 'cash transfer'])) return 'Transfers';
    if (_has(d, ['unit trust', 'treasury', 't-bill', 'bond', 'stanbic securities',
                  'dyer and blair', 'kcb securities', 'dfcu securities',
                  'investment'])) return 'Investments';
    if (_has(d, ['shopping', 'clothes', 'fashion', 'shoes', 'sport', 'electronics',
                  'phone top', 'appliance', 'game', 'toy', 'jumia', 'kilimall'])) return 'Shopping';
    if (_has(d, ['bar', 'cinema', 'movie', 'club', 'event ticket', 'hotel stay',
                  'recreation', 'spa', 'gym', 'fitness'])) return 'Entertainment';
    if (_has(d, ['airtime', 'bundle', 'sms pack', 'data bundle', 'top-up',
                  'topup'])) return 'Airtime & Data';

    return 'Other';
  }

  // ── Parsing helpers ────────────────────────────────────────────────────────

  static List<String> _splitCsv(String line) {
    final result = <String>[];
    final buf = StringBuffer();
    var inQuotes = false;

    for (var i = 0; i < line.length; i++) {
      final c = line[i];
      if (c == '"') {
        inQuotes = !inQuotes;
      } else if (c == ',' && !inQuotes) {
        result.add(buf.toString().trim());
        buf.clear();
      } else {
        buf.write(c);
      }
    }
    result.add(buf.toString().trim());
    return result;
  }

  static String? _col(List<String> cols, int? idx) {
    if (idx == null || idx >= cols.length) return null;
    final v = cols[idx].trim();
    return v.isEmpty ? null : v;
  }

  static double? _parseAmount(String s) {
    s = s.trim().replaceAll(',', '').replaceAll(' ', '');
    if (s.isEmpty || s == '-' || s == '–') return null;
    if (s.startsWith('(') && s.endsWith(')')) {
      s = '-${s.substring(1, s.length - 1)}';
    }
    return double.tryParse(s);
  }

  static DateTime? _parseDate(String s) {
    s = s.trim();
    if (s.isEmpty) return null;

    final dmy   = RegExp(r'^(\d{1,2})[\/\-\.](\d{1,2})[\/\-\.](\d{4})$');
    final ymd   = RegExp(r'^(\d{4})[\/\-\.](\d{1,2})[\/\-\.](\d{1,2})$');
    final dmy3  = RegExp(r'^(\d{1,2})[\/\-\. ]([A-Za-z]{3})[\/\-\. ](\d{4})$');
    final mdy3  = RegExp(r'^([A-Za-z]{3})[\.\/\-\s]+(\d{1,2})[,\s]+(\d{4})$');
    final dmy2  = RegExp(r'^(\d{1,2})[\/\-\.](\d{1,2})[\/\-\.](\d{2})$');
    // ISO datetime prefix (2024-05-12T...)
    final iso   = RegExp(r'^(\d{4})-(\d{2})-(\d{2})');

    Match? m;
    if ((m = iso.firstMatch(s)) != null) {
      return DateTime.tryParse('${m!.group(1)}-${m.group(2)}-${m.group(3)}');
    }
    if ((m = ymd.firstMatch(s)) != null) {
      return DateTime.tryParse(
          '${m!.group(1)}-${m.group(2)!.padLeft(2,'0')}-${m.group(3)!.padLeft(2,'0')}');
    }
    if ((m = dmy.firstMatch(s)) != null) {
      return DateTime.tryParse(
          '${m!.group(3)}-${m.group(2)!.padLeft(2,'0')}-${m.group(1)!.padLeft(2,'0')}');
    }
    if ((m = dmy3.firstMatch(s)) != null) {
      final mon = _monthNum(m!.group(2)!);
      if (mon == null) return null;
      return DateTime.tryParse(
          '${m.group(3)}-${mon.toString().padLeft(2,'0')}-${m.group(1)!.padLeft(2,'0')}');
    }
    if ((m = mdy3.firstMatch(s)) != null) {
      final mon = _monthNum(m!.group(1)!);
      if (mon == null) return null;
      return DateTime.tryParse(
          '${m.group(3)}-${mon.toString().padLeft(2,'0')}-${m.group(2)!.padLeft(2,'0')}');
    }
    if ((m = dmy2.firstMatch(s)) != null) {
      final yy = int.parse(m!.group(3)!);
      final year = yy < 50 ? 2000 + yy : 1900 + yy;
      return DateTime.tryParse(
          '$year-${m.group(2)!.padLeft(2,'0')}-${m.group(1)!.padLeft(2,'0')}');
    }
    return DateTime.tryParse(s);
  }

  static int? _monthNum(String mon) {
    const months = {
      'jan':1,'feb':2,'mar':3,'apr':4,'may':5,'jun':6,
      'jul':7,'aug':8,'sep':9,'oct':10,'nov':11,'dec':12,
    };
    if (mon.length < 3) return null;
    return months[mon.toLowerCase().substring(0,3)];
  }

  static bool _has(String text, List<String> kw) =>
      kw.any((k) => text.contains(k));
}

// ── Column index map ──────────────────────────────────────────────────────────

class _ColMap {
  final int date;
  final int desc;
  final int? ref;
  final int? debit;
  final int? credit;
  final int? amount;
  final int? balance;

  const _ColMap({
    required this.date,
    required this.desc,
    this.ref,
    this.debit,
    this.credit,
    this.amount,
    this.balance,
  });
}

/// Partial hints from keyword matching on the header row.
class _HintMap {
  final int? date;
  final int? desc;
  final int? ref;
  final int? debit;
  final int? credit;
  final int? amount;
  final int? balance;

  const _HintMap({
    this.date, this.desc, this.ref,
    this.debit, this.credit, this.amount, this.balance,
  });
}
