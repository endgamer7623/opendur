"""
OpenDur — Investments Router
==============================
Full CRUD + portfolio summary + USE price sync endpoints.
"""

from datetime import datetime, timedelta, timezone
from typing import Optional
from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel

from core.dependencies import get_current_uid, get_firestore
from services.use_price_service import USEPriceService

router = APIRouter(prefix="/investments", tags=["investments"])


# ── Pydantic schemas ──────────────────────────────────────────────────────────

class InvestmentCreate(BaseModel):
    asset_type: str
    name: str
    institution: str
    capital_invested: float
    current_value: float
    currency: str = "UGX"
    purchase_date: datetime
    interest_rate: float = 0.0
    interest_rate_type: str = "annual"
    maturity_date: Optional[datetime] = None
    units: float = 0.0
    price_per_unit: float = 0.0
    current_price_per_unit: float = 0.0
    dividends_received: float = 0.0
    notes: str = ""
    target_allocation_pct: float = 0.0
    use_live_pricing: bool = False


class InvestmentUpdate(BaseModel):
    name: Optional[str] = None
    institution: Optional[str] = None
    current_value: Optional[float] = None
    current_price_per_unit: Optional[float] = None
    dividends_received: Optional[float] = None
    notes: Optional[str] = None
    target_allocation_pct: Optional[float] = None
    is_active: Optional[bool] = None
    maturity_date: Optional[datetime] = None


class PriceUpdateRequest(BaseModel):
    new_price_per_unit: float


class ValueUpdateRequest(BaseModel):
    new_value: float
    note: Optional[str] = None


class DividendRequest(BaseModel):
    amount: float


class PortfolioSummaryResponse(BaseModel):
    total_capital: float
    total_current_value: float
    total_dividends: float
    overall_roi_pct: float
    total_gain: float
    active_count: int
    value_by_type: dict[str, float]
    maturing_within_30_days: list[dict]


# ── Helper ────────────────────────────────────────────────────────────────────

def _computed_value(data: dict) -> float:
    """Auto-calculate current value for fixed-return assets."""
    asset_type = data.get("asset_type", "")
    fixed_return_types = {"treasuryBonds", "treasuryBills", "fixedDeposit"}

    if asset_type in fixed_return_types:
        capital = float(data.get("capital_invested", 0))
        rate = float(data.get("interest_rate", 0))
        purchase_ts = data.get("purchase_date")
        maturity_ts = data.get("maturity_date")

        if purchase_ts and rate > 0:
            purchase = purchase_ts.datetime if hasattr(purchase_ts, "datetime") else purchase_ts
            if purchase.tzinfo is None:
                purchase = purchase.replace(tzinfo=timezone.utc)
            now = datetime.now(timezone.utc)
            maturity = None
            if maturity_ts:
                maturity = maturity_ts.datetime if hasattr(maturity_ts, "datetime") else maturity_ts
                if maturity.tzinfo is None:
                    maturity = maturity.replace(tzinfo=timezone.utc)
            effective_end = min(now, maturity) if maturity else now
            days = (effective_end - purchase).days
            if days > 0:
                return capital * (1 + (rate / 100) * (days / 365))
        return capital

    elif asset_type in {"mtnShares", "airtelShares", "unitTrust", "moneyMarketFund"}:
        units = float(data.get("units", 0))
        price = float(data.get("current_price_per_unit", 0))
        if units > 0 and price > 0:
            return units * price
        return float(data.get("current_value", 0))

    else:
        return float(data.get("current_value", 0))


def _doc_to_dict(doc) -> dict:
    data = doc.to_dict()
    data["id"] = doc.id
    # Convert timestamps
    for f in ("purchase_date", "maturity_date", "created_at", "updated_at",
              "last_price_update", "closed_at", "paid_at"):
        if f in data and data[f] is not None:
            ts = data[f]
            data[f] = ts.datetime if hasattr(ts, "datetime") else ts
    data["computed_value"] = _computed_value(data)
    return data


# ── Routes ────────────────────────────────────────────────────────────────────

@router.get("", response_model=list[dict])
async def list_investments(
    uid: str = Depends(get_current_uid),
    db=Depends(get_firestore),
):
    docs = (
        db.collection("users").document(uid)
        .collection("investments")
        .order_by("purchase_date", direction="DESCENDING")
        .stream()
    )
    return [_doc_to_dict(d) for d in docs]


@router.get("/summary", response_model=PortfolioSummaryResponse)
async def get_portfolio_summary(
    uid: str = Depends(get_current_uid),
    db=Depends(get_firestore),
):
    """
    Returns a full portfolio summary including:
    - Total capital invested
    - Total current value (auto-calculated for fixed-return assets)
    - Overall ROI %
    - Value breakdown by asset type
    - Investments maturing within 30 days
    """
    docs = list(
        db.collection("users").document(uid)
        .collection("investments")
        .where("is_active", "==", True)
        .stream()
    )

    total_capital = 0.0
    total_value = 0.0
    total_dividends = 0.0
    value_by_type: dict[str, float] = {}
    maturing_soon = []
    now = datetime.now(timezone.utc)
    cutoff = now + timedelta(days=30)

    for doc in docs:
        data = doc.to_dict()
        data["id"] = doc.id

        capital = float(data.get("capital_invested", 0))
        value = _computed_value(data)
        dividends = float(data.get("dividends_received", 0))
        asset_type = data.get("asset_type", "unknown")

        total_capital += capital
        total_value += value
        total_dividends += dividends
        value_by_type[asset_type] = value_by_type.get(asset_type, 0) + value

        # Check maturity
        maturity_ts = data.get("maturity_date")
        if maturity_ts:
            maturity = maturity_ts.datetime if hasattr(maturity_ts, "datetime") else maturity_ts
            if maturity.tzinfo is None:
                maturity = maturity.replace(tzinfo=timezone.utc)
            if now < maturity <= cutoff:
                days_left = (maturity - now).days
                maturing_soon.append({
                    "id": data["id"],
                    "name": data.get("name", ""),
                    "asset_type": asset_type,
                    "current_value": value,
                    "maturity_date": maturity.isoformat(),
                    "days_until_maturity": days_left,
                })

    gain = total_value - total_capital
    roi = ((gain + total_dividends) / total_capital * 100) if total_capital > 0 else 0.0

    return PortfolioSummaryResponse(
        total_capital=round(total_capital, 2),
        total_current_value=round(total_value, 2),
        total_dividends=round(total_dividends, 2),
        overall_roi_pct=round(roi, 2),
        total_gain=round(gain, 2),
        active_count=len(docs),
        value_by_type={k: round(v, 2) for k, v in value_by_type.items()},
        maturing_within_30_days=sorted(
            maturing_soon, key=lambda x: x["days_until_maturity"]
        ),
    )


@router.post("", status_code=status.HTTP_201_CREATED)
async def create_investment(
    payload: InvestmentCreate,
    uid: str = Depends(get_current_uid),
    db=Depends(get_firestore),
):
    import uuid
    from google.cloud.firestore import SERVER_TIMESTAMP

    inv_id = str(uuid.uuid4())
    data = payload.model_dump()
    data.update({
        "id": inv_id,
        "is_active": True,
        "allocation_buffer": 0.0,
        "created_at": SERVER_TIMESTAMP,
        "updated_at": SERVER_TIMESTAMP,
    })

    db.collection("users").document(uid).collection("investments").document(inv_id).set(data)

    # Save a portfolio snapshot
    await _save_portfolio_snapshot(uid, db)

    doc = db.collection("users").document(uid).collection("investments").document(inv_id).get()
    return _doc_to_dict(doc)


@router.patch("/{investment_id}")
async def update_investment(
    investment_id: str,
    payload: InvestmentUpdate,
    uid: str = Depends(get_current_uid),
    db=Depends(get_firestore),
):
    from google.cloud.firestore import SERVER_TIMESTAMP

    ref = db.collection("users").document(uid).collection("investments").document(investment_id)
    if not ref.get().exists:
        raise HTTPException(status_code=404, detail="Investment not found")

    updates = {k: v for k, v in payload.model_dump(exclude_unset=True).items() if v is not None}
    updates["updated_at"] = SERVER_TIMESTAMP
    ref.update(updates)
    return _doc_to_dict(ref.get())


@router.delete("/{investment_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_investment(
    investment_id: str,
    uid: str = Depends(get_current_uid),
    db=Depends(get_firestore),
):
    ref = db.collection("users").document(uid).collection("investments").document(investment_id)
    if not ref.get().exists:
        raise HTTPException(status_code=404, detail="Investment not found")
    ref.delete()
    await _save_portfolio_snapshot(uid, db)


@router.post("/{investment_id}/update-price")
async def update_unit_price(
    investment_id: str,
    payload: PriceUpdateRequest,
    uid: str = Depends(get_current_uid),
    db=Depends(get_firestore),
):
    """Manually update the price per unit for equity/fund investments."""
    from google.cloud.firestore import SERVER_TIMESTAMP

    ref = db.collection("users").document(uid).collection("investments").document(investment_id)
    if not ref.get().exists:
        raise HTTPException(status_code=404, detail="Investment not found")

    ref.update({
        "current_price_per_unit": payload.new_price_per_unit,
        "last_price_update": SERVER_TIMESTAMP,
        "updated_at": SERVER_TIMESTAMP,
    })
    await _save_portfolio_snapshot(uid, db)
    return _doc_to_dict(ref.get())


@router.post("/{investment_id}/update-value")
async def update_illiquid_value(
    investment_id: str,
    payload: ValueUpdateRequest,
    uid: str = Depends(get_current_uid),
    db=Depends(get_firestore),
):
    """Update estimated value for Real Estate and Agribusiness investments."""
    from google.cloud.firestore import SERVER_TIMESTAMP

    ref = db.collection("users").document(uid).collection("investments").document(investment_id)
    doc = ref.get()
    if not doc.exists:
        raise HTTPException(status_code=404, detail="Investment not found")

    updates: dict = {
        "current_value": payload.new_value,
        "last_price_update": SERVER_TIMESTAMP,
        "updated_at": SERVER_TIMESTAMP,
    }
    if payload.note:
        updates["notes"] = payload.note

    ref.update(updates)
    await _save_portfolio_snapshot(uid, db)
    return _doc_to_dict(ref.get())


@router.post("/{investment_id}/log-dividend")
async def log_dividend(
    investment_id: str,
    payload: DividendRequest,
    uid: str = Depends(get_current_uid),
    db=Depends(get_firestore),
):
    """Log a dividend or interest payment received for an investment."""
    from google.cloud.firestore import SERVER_TIMESTAMP

    ref = db.collection("users").document(uid).collection("investments").document(investment_id)
    doc = ref.get()
    if not doc.exists:
        raise HTTPException(status_code=404, detail="Investment not found")

    current = float(doc.to_dict().get("dividends_received", 0))
    ref.update({
        "dividends_received": current + payload.amount,
        "updated_at": SERVER_TIMESTAMP,
    })
    return {"dividends_received": current + payload.amount}


@router.post("/sync-use-prices")
async def sync_use_prices(
    uid: str = Depends(get_current_uid),
    db=Depends(get_firestore),
):
    """
    Sync Uganda Securities Exchange prices for all live-priced investments.
    Currently uses a stub price map — replace with real USE API when available.
    """
    from google.cloud.firestore import SERVER_TIMESTAMP

    service = USEPriceService()
    prices = await service.fetch_prices()

    ticker_map = {
        "mtnShares": "MTNUG",
        "airtelShares": "AIRTU",
    }

    docs = list(
        db.collection("users").document(uid)
        .collection("investments")
        .where("use_live_pricing", "==", True)
        .where("is_active", "==", True)
        .stream()
    )

    updated = 0
    batch = db.batch()

    for doc in docs:
        data = doc.to_dict()
        asset_type = data.get("asset_type", "")
        ticker = ticker_map.get(asset_type)

        if ticker and ticker in prices:
            batch.update(doc.reference, {
                "current_price_per_unit": prices[ticker],
                "last_price_update": SERVER_TIMESTAMP,
                "updated_at": SERVER_TIMESTAMP,
            })
            updated += 1

    if updated > 0:
        batch.commit()
        await _save_portfolio_snapshot(uid, db)

    return {
        "updated_count": updated,
        "prices_fetched": prices,
        "message": f"Updated {updated} investment(s) with latest USE prices.",
    }


@router.get("/history")
async def get_portfolio_history(
    uid: str = Depends(get_current_uid),
    db=Depends(get_firestore),
):
    """Returns monthly portfolio value snapshots for history chart."""
    docs = list(
        db.collection("users").document(uid)
        .collection("portfolio_snapshots")
        .order_by("date")
        .limit(24)
        .stream()
    )
    return [
        {
            "date": d.to_dict()["date"].datetime.isoformat()
            if hasattr(d.to_dict().get("date"), "datetime")
            else str(d.to_dict().get("date")),
            "total_value": d.to_dict().get("total_value", 0),
            "total_capital": d.to_dict().get("total_capital", 0),
        }
        for d in docs
    ]


# ── Internal helper ───────────────────────────────────────────────────────────

async def _save_portfolio_snapshot(uid: str, db):
    """Save a daily portfolio snapshot for history tracking."""
    from google.cloud.firestore import SERVER_TIMESTAMP

    docs = list(
        db.collection("users").document(uid)
        .collection("investments")
        .where("is_active", "==", True)
        .stream()
    )

    total_value = 0.0
    total_capital = 0.0
    for doc in docs:
        data = doc.to_dict()
        data["id"] = doc.id
        total_value += _computed_value(data)
        total_capital += float(data.get("capital_invested", 0))

    snapshot_id = datetime.now().strftime("%Y-%m-%d")
    db.collection("users").document(uid).collection("portfolio_snapshots").document(snapshot_id).set({
        "date": SERVER_TIMESTAMP,
        "total_value": round(total_value, 2),
        "total_capital": round(total_capital, 2),
    })