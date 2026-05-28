/// ROI and financial calculation helpers.
abstract final class RoiCalculator {
  /// Simple ROI: ((current - capital) / capital) * 100
  static double simpleRoi(double capital, double current) {
    if (capital <= 0) return 0.0;
    return ((current - capital) / capital) * 100;
  }

  /// Annualised ROI based on days held
  static double annualisedRoi(double capital, double current, int daysHeld) {
    if (capital <= 0 || daysHeld <= 0) return 0.0;
    final roi = simpleRoi(capital, current) / 100;
    final years = daysHeld / 365.25;
    return (roi / years) * 100;
  }

  /// Portfolio total capital
  static double totalCapital(List<({double capital})> investments) =>
      investments.fold(0.0, (s, i) => s + i.capital);

  /// Portfolio total current value
  static double totalValue(List<({double value})> investments) =>
      investments.fold(0.0, (s, i) => s + i.value);

  /// Overall portfolio ROI %
  static double portfolioRoi(double totalCapital, double totalValue) =>
      simpleRoi(totalCapital, totalValue);

  /// Monthly return from annual interest rate
  static double monthlyFromAnnual(double annualRate) => annualRate / 12;

  /// Expected value at maturity (simple interest)
  static double maturityValue(
      double principal, double annualRate, int daysToMaturity) {
    final years = daysToMaturity / 365.25;
    return principal * (1 + (annualRate / 100) * years);
  }
}
