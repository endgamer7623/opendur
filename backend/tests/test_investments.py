"""
Unit tests for investment model calculations.

Run with: pytest backend/tests/test_investments.py -v
"""
import sys
import os

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))

from datetime import datetime, timedelta
from models.investment import Investment, AssetType, InterestRateType


def make_investment(
    capital: float,
    current: float,
    days_held: int = 180,
    maturity_days: int | None = None,
) -> Investment:
    purchase = datetime.utcnow() - timedelta(days=days_held)
    maturity = datetime.utcnow() + timedelta(days=maturity_days) if maturity_days else None
    return Investment(
        id="test",
        asset_type=AssetType.TREASURY_BONDS,
        name="Test Bond",
        capital_invested=capital,
        current_value=current,
        purchase_date=purchase,
        maturity_date=maturity,
    )


def test_roi_calculation():
    inv = make_investment(capital=1_000_000, current=1_165_000)
    assert abs(inv.roi_pct - 16.5) < 0.1
    print(f"✅ ROI: {inv.roi_pct:.2f}%")


def test_negative_roi():
    inv = make_investment(capital=1_000_000, current=850_000)
    assert inv.roi_pct < 0
    print(f"✅ Negative ROI: {inv.roi_pct:.2f}%")


def test_zero_capital_roi():
    inv = make_investment(capital=0, current=0)
    assert inv.roi_pct == 0.0
    print("✅ Zero capital ROI = 0")


def test_days_to_maturity():
    inv = make_investment(capital=1_000_000, current=1_000_000, maturity_days=84)
    assert inv.days_to_maturity is not None
    assert 83 <= inv.days_to_maturity <= 85
    print(f"✅ Days to maturity: {inv.days_to_maturity}")


def test_no_maturity_date():
    inv = make_investment(capital=1_000_000, current=1_000_000)
    assert inv.days_to_maturity is None
    print("✅ No maturity date → None")


def test_maturing_soon():
    inv = make_investment(capital=1_000_000, current=1_000_000, maturity_days=25)
    assert inv.is_maturing_soon  # type: ignore
    print(f"✅ Maturing soon: {inv.days_to_maturity} days")


if __name__ == "__main__":
    test_roi_calculation()
    test_negative_roi()
    test_zero_capital_roi()
    test_days_to_maturity()
    test_no_maturity_date()
    print("\n🎉 All investment model tests passed!")
