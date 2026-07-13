import 'package:flutter/material.dart';
import 'package:opendur/features/bills/domain/bill_model.dart';

/// Brand identity for a bill: its logo asset, card colour and foreground colour.
///
/// [asset] is null when no company logo matches — the card then falls back to
/// the category colour and emoji.
class BillBrand {
  final String? asset;
  final Color color;
  final Color onColor;

  const BillBrand({this.asset, required this.color, required this.onColor});
}

const _white = Colors.white;
const _ink = Color(0xFF15150F);

/// Keyword → brand. Ordered most-specific first; matched via `name.contains`.
const _catalog = <String, BillBrand>{
  'spotify': BillBrand(
    asset: 'assets/logos/spotify.png',
    color: Color(0xFF1DB954),
    onColor: _white,
  ),
  'netflix': BillBrand(
    asset: 'assets/logos/netflix.png',
    color: Color(0xFF141414),
    onColor: _white,
  ),
  'apple': BillBrand(
    asset: 'assets/logos/apple.png',
    color: Color(0xFFE9E9EE),
    onColor: _ink,
  ),
  'icloud': BillBrand(
    asset: 'assets/logos/apple.png',
    color: Color(0xFFE9E9EE),
    onColor: _ink,
  ),
  // Phone bills → Apple logo (per request).
  'phone': BillBrand(
    asset: 'assets/logos/apple.png',
    color: Color(0xFFE9E9EE),
    onColor: _ink,
  ),
  'dropbox': BillBrand(
    asset: 'assets/logos/dropbox.png',
    color: Color(0xFF0061FF),
    onColor: _white,
  ),
  'youtube': BillBrand(
    asset: 'assets/logos/youtube.png',
    color: Color(0xFFFF0000),
    onColor: _white,
  ),
  'prime': BillBrand(
    asset: 'assets/logos/amazon.png',
    color: Color(0xFF232F3E),
    onColor: _white,
  ),
  'amazon': BillBrand(
    asset: 'assets/logos/amazon.png',
    color: Color(0xFF232F3E),
    onColor: _white,
  ),
  'hulu': BillBrand(
    asset: 'assets/logos/hulu.png',
    color: Color(0xFF1CE783),
    onColor: _ink,
  ),
  'hbo': BillBrand(
    asset: 'assets/logos/hbomax.png',
    color: Color(0xFF5A2AA5),
    onColor: _white,
  ),
  'office': BillBrand(
    asset: 'assets/logos/microsoft.png',
    color: Color(0xFF2B2B2B),
    onColor: _white,
  ),
  'microsoft': BillBrand(
    asset: 'assets/logos/microsoft.png',
    color: Color(0xFF2B2B2B),
    onColor: _white,
  ),
  'xbox': BillBrand(
    asset: 'assets/logos/microsoft.png',
    color: Color(0xFF107C10),
    onColor: _white,
  ),
  'adobe': BillBrand(
    asset: 'assets/logos/adobe.png',
    color: Color(0xFFED2224),
    onColor: _white,
  ),
  'paypal': BillBrand(
    asset: 'assets/logos/paypal.png',
    color: Color(0xFF003087),
    onColor: _white,
  ),
  'uber': BillBrand(
    asset: 'assets/logos/uber.png',
    color: Color(0xFF000000),
    onColor: _white,
  ),
  'airtel': BillBrand(
    asset: 'assets/logos/airtel.png',
    color: Color(0xFFE40000),
    onColor: _white,
  ),
  'mtn': BillBrand(
    asset: 'assets/logos/mtn.png',
    color: Color(0xFFFFCB05),
    onColor: _ink,
  ),
  'notion': BillBrand(
    asset: 'assets/logos/notion.png',
    color: Color(0xFFF7F7F5),
    onColor: _ink,
  ),
  'github': BillBrand(
    asset: 'assets/logos/github.png',
    color: Color(0xFF24292E),
    onColor: _white,
  ),
  'slack': BillBrand(
    asset: 'assets/logos/slack.png',
    color: Color(0xFF4A154B),
    onColor: _white,
  ),
  // Claude / Anthropic subscription.
  'claude': BillBrand(
    asset: 'assets/logos/claude.png',
    color: Color(0xFFCC785C),
    onColor: _white,
  ),
  'anthropic': BillBrand(
    asset: 'assets/logos/claude.png',
    color: Color(0xFFCC785C),
    onColor: _white,
  ),
  // Groceries → 7-Eleven.
  'grocer': BillBrand(
    asset: 'assets/logos/seven.png',
    color: Color(0xFF00703C),
    onColor: _white,
  ),
  // Transport / commute → Suica card.
  'transport': BillBrand(
    asset: 'assets/logos/suica.png',
    color: Color(0xFF3AA935),
    onColor: _white,
  ),
  'commute': BillBrand(
    asset: 'assets/logos/suica.png',
    color: Color(0xFF3AA935),
    onColor: _white,
  ),
  'suica': BillBrand(
    asset: 'assets/logos/suica.png',
    color: Color(0xFF3AA935),
    onColor: _white,
  ),
  'google': BillBrand(
    asset: 'assets/logos/google.png',
    color: Color(0xFFF1F3F4),
    onColor: _ink,
  ),
  'gmail': BillBrand(
    asset: 'assets/logos/google.png',
    color: Color(0xFFF1F3F4),
    onColor: _ink,
  ),
};

/// Fallback card colour per category (used when no brand logo matches).
Color _categoryColor(BillCategory category) => switch (category) {
  BillCategory.rent => const Color(0xFF3B5BDB),
  BillCategory.utility => const Color(0xFFE8590C),
  BillCategory.subscription => const Color(0xFF7048E8),
  BillCategory.loan => const Color(0xFF0CA678),
  BillCategory.insurance => const Color(0xFF1098AD),
  BillCategory.other => const Color(0xFF495057),
};

/// Resolve a bill to its brand. Always returns a brand — falling back to a
/// category-coloured card with no logo when nothing matches.
BillBrand brandFor(BillModel bill) {
  final n = bill.name.toLowerCase();
  for (final entry in _catalog.entries) {
    if (n.contains(entry.key)) return entry.value;
  }
  return BillBrand(
    asset: null,
    color: _categoryColor(bill.category),
    onColor: _white,
  );
}
