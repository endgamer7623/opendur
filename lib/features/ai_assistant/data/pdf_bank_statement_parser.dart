import 'dart:typed_data';

import 'package:syncfusion_flutter_pdf/pdf.dart';

import 'package:opendur/features/ai_assistant/data/bank_statement_parser.dart';
import 'package:opendur/features/ai_assistant/domain/bank_transaction_model.dart';

/// Extracts transactions from PDF bank statements in any layout.
///
/// Core algorithm — two phases:
///
/// PHASE 1 — Block grouping
///   Each transaction in a PDF statement occupies one or more lines.
///   A new transaction always begins on a line that starts with a date.
///   Subsequent lines (until the next date-start) are continuations of the
///   same transaction (wrapped description, continuation of amounts, etc.).
///   Lines are grouped into "blocks" accordingly.
///
/// PHASE 2 — Balance-comparison amount resolution
///   Every block's last numeric token is taken as the running balance.
///   The actual transaction amount is derived as:
///     amount[i] = balance[i] − balance[i+1]   (i+1 is the older/lower row)
///   If positive → credit; if negative → debit.
///   This requires NO knowledge of which column is "DEBIT" vs "CREDIT" and
///   correctly handles any bank layout, including formats where both the
///   transaction amount and the balance appear on the same line.
class PdfBankStatementParser {
  // A line that STARTS a new transaction: begins with dd-mm-yyyy (or similar)
  static final _txnStartRe = RegExp(
    r'^\d{2}[\/\-\.]\d{2}[\/\-\.]\d{4}\b',
    caseSensitive: false,
  );

  // Financial amounts: require either comma-grouping OR 2 decimal places.
  // This avoids matching reference numbers like "250923601711".
  static final _amtRe = RegExp(
    r'\d{1,3}(?:,\d{3})+(?:\.\d{1,2})?'  // 1,234,567 or 1,234,567.89
    r'|\d+\.\d{2}',                         // 750.00  or  0.00
  );

  // Date tokens for stripping from description
  static final _dateTokenRe = RegExp(
    r'\d{2}[\/\-\.]\d{2}[\/\-\.]\d{4}|\d{4}[\/\-]\d{2}[\/\-]\d{2}',
    caseSensitive: false,
  );

  // Time tokens for stripping (e.g. 19:49:37)
  static final _timeTokenRe = RegExp(r'\d{1,2}:\d{2}(?::\d{2})?');

  // Table header that marks where transaction rows begin
  static final _headerRe = RegExp(
    r'tran\s+date|value\s+date|trans\s+date|date\s+description'
    r'|description.*debit|narrative.*debit|particulars.*debit',
    caseSensitive: false,
  );

  // Lines to skip entirely (page headers, account info, footers, totals)
  static final _skipRe = RegExp(
    r'^(?:page\s+\d|statement\s+of\s+account|account\s+name|account\s+number'
    r'|account\s+currency|address\s*:|branch\s*:|type\s+of\s+account'
    r'|statement\s+period|book\s+balance|cleared\s+balance|un\s?cleared'
    r'|sanction\s+limit|opening\s+bal|closing\s+bal|total\s+no'
    r'|total\s+debit|total\s+credit|directors|ugandan|customer\s+deposit'
    r'|call\s+cent|toll\s+free|whatsapp|swift|web\s*:|dfcu\s+bank)',
    caseSensitive: false,
  );

  // Stop processing when we hit the totals footer
  static final _stopRe = RegExp(
    r'^total\s+no\.?\s+of|^total\s+debit|^total\s+credit',
    caseSensitive: false,
  );

  static List<BankTransactionModel> parse(Uint8List pdfBytes) {
    PdfDocument? doc;
    try {
      doc = PdfDocument(inputBytes: pdfBytes);
      final extractor = PdfTextExtractor(doc);
      final text = extractor.extractText();
      return _fromText(text);
    } catch (_) {
      return [];
    } finally {
      doc?.dispose();
    }
  }

  static List<BankTransactionModel> _fromText(String raw) {
    // ── Extract opening balance (used for the oldest transaction) ─────────────
    double openingBalance = 0.0;
    final openRe = RegExp(
      r'opening\s+bal\.?\s*([\d,]+(?:\.\d{1,2})?)',
      caseSensitive: false,
    );
    final openMatch = openRe.firstMatch(raw);
    if (openMatch != null) {
      openingBalance =
          double.tryParse(openMatch.group(1)!.replaceAll(',', '')) ?? 0.0;
    }

    final lines = raw
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split('\n')
        .map((l) => l.trim())
        .toList();

    // ── Phase 1: group lines into transaction blocks ───────────────────────────
    final blocks = <List<String>>[];
    List<String>? current;
    bool inTable = false;

    for (final line in lines) {
      if (line.isEmpty) continue;

      if (_stopRe.hasMatch(line)) break;
      if (_skipRe.hasMatch(line)) continue;

      if (_headerRe.hasMatch(line)) {
        inTable = true;
        continue;
      }

      if (!inTable) continue;

      if (_txnStartRe.hasMatch(line)) {
        if (current != null && current.isNotEmpty) blocks.add(current);
        current = [line];
      } else if (current != null) {
        current.add(line);
      }
    }
    if (current != null && current.isNotEmpty) blocks.add(current);

    if (blocks.isEmpty) return [];

    // ── Phase 2: parse each block into (dateStr, desc, balance) ──────────────
    final rows = <_Row>[];
    for (final block in blocks) {
      final row = _parseBlock(block);
      if (row != null) rows.add(row);
    }

    if (rows.isEmpty) return [];

    // ── Phase 3: derive amount from consecutive balance comparison ─────────────
    // PDF order is newest-first; rows[0] is newest.
    final txns = <BankTransactionModel>[];
    for (var i = 0; i < rows.length; i++) {
      final row = rows[i];
      // The row that is one position older in the PDF has the "before" balance.
      final olderBalance =
          i + 1 < rows.length ? rows[i + 1].balance : openingBalance;

      final amount = row.balance - olderBalance;
      // Skip genuinely zero-amount entries (shouldn't happen, but be safe).
      if (amount == 0.0) continue;

      final date = _parseDate(row.dateStr);
      if (date == null) continue;

      txns.add(BankTransactionModel(
        id: 'pdf_$i',
        date: date,
        description: row.desc,
        amount: amount, // positive = credit, negative = debit
        category: BankStatementParser.categorize(row.desc),
        runningBalance: row.balance,
      ));
    }

    txns.sort((a, b) => b.date.compareTo(a.date));
    return txns;
  }

  // ── Block parser ─────────────────────────────────────────────────────────────

  static _Row? _parseBlock(List<String> blockLines) {
    // Date comes from the first line of the block.
    final dateMatch = _txnStartRe.firstMatch(blockLines[0]);
    if (dateMatch == null) return null;
    final dateStr = dateMatch.group(0)!;

    // Find the last line in the block that contains financial amounts.
    // That line holds the transaction amount + running balance.
    List<RegExpMatch> amtMatches = [];
    for (var i = blockLines.length - 1; i >= 0; i--) {
      amtMatches = _amtRe.allMatches(blockLines[i]).toList();
      if (amtMatches.isNotEmpty) break;
    }
    if (amtMatches.isEmpty) return null;

    // Running balance = the LAST amount token on the amounts line (by position).
    final balance =
        double.tryParse(amtMatches.last.group(0)!.replaceAll(',', ''));
    if (balance == null) return null;

    // Description = join all block lines, then strip dates, times, and amounts.
    final joined = blockLines.join(' ');
    String desc = joined
        .replaceAll(_dateTokenRe, ' ')
        .replaceAll(_timeTokenRe, ' ')
        .replaceAll(_amtRe, ' ')
        // Remove trailing country/location suffixes like "US_", "JP_", "GB_"
        .replaceAll(RegExp(r'\b[A-Z]{2}_\b'), ' ')
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .trim();

    if (desc.isEmpty) desc = 'Transaction';

    return _Row(dateStr: dateStr, desc: desc, balance: balance);
  }

  // ── Date parser ──────────────────────────────────────────────────────────────

  static DateTime? _parseDate(String s) {
    s = s.trim();
    // dd-mm-yyyy (DFCU format)
    final dmy = RegExp(r'^(\d{2})[\/\-\.](\d{2})[\/\-\.](\d{4})$');
    // yyyy-mm-dd
    final ymd = RegExp(r'^(\d{4})[\/\-\.](\d{2})[\/\-\.](\d{2})$');

    Match? m;
    if ((m = dmy.firstMatch(s)) != null) {
      return DateTime.tryParse(
          '${m!.group(3)}-${m.group(2)}-${m.group(1)}');
    }
    if ((m = ymd.firstMatch(s)) != null) {
      return DateTime.tryParse(
          '${m!.group(1)}-${m.group(2)}-${m.group(3)}');
    }
    return DateTime.tryParse(s);
  }
}

class _Row {
  final String dateStr;
  final String desc;
  final double balance;
  const _Row({required this.dateStr, required this.desc, required this.balance});
}
