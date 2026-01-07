# Business Rules (Loyalty Points)

## Enrollment
- Customers are enrolled as loyalty members (see `LoyaltyMembers` table).
- A customer must be an active loyalty member to earn or redeem points.

## Earning Points
- Points are earned from eligible purchases.
- Points calculation is implemented in `dbo.fn_CalculatePoints` and awarded by `EarnPointsForTransaction`.

## Redeeming Points
- Redemption is performed by the `RedeemPoints` stored procedure.
- Validation rules:
  - Cannot redeem more than the current points balance.
  - Balance must never go negative.
  - Redemption is recorded in `LoyaltyPointsLedger` with a negative points movement.

## Ledger & Balance
- `LoyaltyPointsLedger` is the source of truth (earn = positive points, redeem = negative points).
- Customer balance is computed as the sum of ledger points (see `dbo.fn_GetCustomerPointsSummary`).

## Auditability
- Every earn/redeem event creates a ledger record with timestamp and type.
