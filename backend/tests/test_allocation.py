"""
Unit tests for AllocationEngine.

Run with: pytest backend/tests/test_allocation.py -v
"""
import sys
import os

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))

from datetime import datetime, timedelta
from services.allocation_engine import AllocationEngine
from models.bill import Bill, BillFrequency, BillCategory
from models.savings import SavingsGoal
from models.user import AllocationRules

engine = AllocationEngine()

# ── Fixtures ──────────────────────────────────────────────────────────────────

def make_bill(id: str, amount: float, days_until_due: int = 5) -> Bill:
    return Bill(
        id=id,
        name=f"Bill {id}",
        amount=amount,
        currency="UGX",
        frequency=BillFrequency.monthly,
        next_due_date=datetime.utcnow() + timedelta(days=days_until_due),
        category=BillCategory.other,
        is_paid=False,
    )


def make_goal(id: str, target: float, current: float = 0) -> SavingsGoal:
    return SavingsGoal(
        id=id,
        name=f"Goal {id}",
        target_amount=target,
        current_amount=current,
        priority=1,
    )


DEFAULT_RULES = AllocationRules(
    savings_pct=20,
    investment_pct=30,
    savings_target_months=3,
    block_investments_if_savings_below_target=True,
    investment_weights={
        "TREASURY_BONDS": 40.0,
        "MONEY_MARKET_FUND": 30.0,
        "MTN_SHARES": 30.0,
    },
)

DEFAULT_WEIGHTS = {
    "TREASURY_BONDS": 40.0,
    "MONEY_MARKET_FUND": 30.0,
    "MTN_SHARES": 30.0,
}


# ── Tests ─────────────────────────────────────────────────────────────────────

def test_normal_allocation():
    """Income is enough for all boxes."""
    bills = [make_bill("b1", 500_000), make_bill("b2", 300_000)]
    goals = [make_goal("g1", 2_000_000, current=500_000)]

    result = engine.allocate(
        income=3_000_000,
        bills=bills,
        savings_goals=goals,
        savings_current=500_000,
        savings_target=2_000_000,
        investment_weights=DEFAULT_WEIGHTS,
        rules=DEFAULT_RULES,
    )

    # Bills should be fully covered
    assert result.bills_allocated == 800_000
    assert set(result.bills_covered) == {"b1", "b2"}
    assert result.bills_partial == []

    # Total allocated should not exceed income
    total = (
        result.bills_allocated
        + result.savings_allocated
        + result.investments_allocated
        + result.unallocated
    )
    assert abs(total - 3_000_000) < 1.0, f"Total mismatch: {total}"

    print(f"✅ Normal allocation: bills={result.bills_allocated:,.0f}, "
          f"savings={result.savings_allocated:,.0f}, "
          f"investments={result.investments_allocated:,.0f}, "
          f"unallocated={result.unallocated:,.0f}")


def test_underfunded():
    """Income is less than total bills due."""
    bills = [make_bill("b1", 1_000_000), make_bill("b2", 2_000_000)]

    result = engine.allocate(
        income=500_000,
        bills=bills,
        savings_goals=[],
        savings_current=0,
        savings_target=0,
        investment_weights=DEFAULT_WEIGHTS,
        rules=DEFAULT_RULES,
    )

    assert result.status == "underfunded"
    assert result.bills_allocated <= 500_000
    assert result.savings_allocated == 0.0
    assert result.investments_allocated == 0.0
    assert len(result.warnings) > 0
    print(f"✅ Underfunded: bills_allocated={result.bills_allocated:,.0f}, warnings={result.warnings}")


def test_emergency_mode():
    """Savings is critically low — all remaining goes to savings."""
    # savings_target = 3_000_000 (3 months), monthly threshold = 1_000_000
    # savings_current = 200_000 which is < 1_000_000 → emergency
    bills = [make_bill("b1", 100_000)]

    result = engine.allocate(
        income=2_000_000,
        bills=bills,
        savings_goals=[make_goal("g1", 3_000_000, current=200_000)],
        savings_current=200_000,
        savings_target=3_000_000,
        investment_weights=DEFAULT_WEIGHTS,
        rules=DEFAULT_RULES,
    )

    assert result.status == "emergency_mode"
    assert result.investments_allocated == 0.0
    assert result.savings_allocated > 0
    print(f"✅ Emergency mode: savings_allocated={result.savings_allocated:,.0f}")


def test_savings_target_met_goes_to_investments():
    """When savings target is already met, surplus goes to investments."""
    bills = [make_bill("b1", 200_000)]

    result = engine.allocate(
        income=3_000_000,
        bills=bills,
        savings_goals=[make_goal("g1", 1_000_000, current=1_000_000)],
        savings_current=1_000_000,
        savings_target=1_000_000,  # already met
        investment_weights=DEFAULT_WEIGHTS,
        rules=AllocationRules(
            savings_pct=20,
            investment_pct=30,
            savings_target_months=3,
            block_investments_if_savings_below_target=False,
            investment_weights=DEFAULT_WEIGHTS,
        ),
    )

    assert result.investments_allocated > 0
    assert result.investment_breakdown != {}
    print(f"✅ Savings met → investments: {result.investments_allocated:,.0f}")


def test_investment_breakdown_sums_to_total():
    """Investment breakdown amounts should sum to investments_allocated."""
    bills = []
    goals = [make_goal("g1", 4_000_000, current=4_000_000)]

    result = engine.allocate(
        income=5_000_000,
        bills=bills,
        savings_goals=goals,
        savings_current=4_000_000,
        savings_target=4_000_000,
        investment_weights=DEFAULT_WEIGHTS,
        rules=AllocationRules(
            investment_pct=50,
            block_investments_if_savings_below_target=False,
            investment_weights=DEFAULT_WEIGHTS,
        ),
    )

    breakdown_total = sum(result.investment_breakdown.values())
    assert abs(breakdown_total - result.investments_allocated) < 1.0, (
        f"Breakdown total {breakdown_total} != investments_allocated {result.investments_allocated}"
    )
    print(f"✅ Investment breakdown sums correctly: {breakdown_total:,.0f}")


if __name__ == "__main__":
    test_normal_allocation()
    test_underfunded()
    test_emergency_mode()
    test_savings_target_met_goes_to_investments()
    test_investment_breakdown_sums_to_total()
    print("\n🎉 All allocation engine tests passed!")
