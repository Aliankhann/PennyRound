# Service contracts (shared by all work packages)

Money is integer CAD cents. Shares are BigDecimal / decimal(24,12). Never floats.
Every mutation of financial state (record, refund, sweep, settings update) runs inside `user.with_lock`.
`Roundup#purchase` is the Transaction (not `#transaction`). `Transaction#roundup`, `Transaction#refund`.

## Ledger
- `Roundups::Calculator.call(amount_cents:, multiplier: 1) -> Integer`
- `Transactions::Record.call(user:, merchant:, amount:, category:, external_id:) -> Transaction`
  `amount` is the raw decimal String from the form. Raises `Transactions::ValidationError` (`#errors`),
  `Transactions::IdempotencyConflict`. Trims the round-up to the weekly cap. Enqueues nothing.
  Server sets occurred_at.
- `Transactions::Refund.call(user:, transaction_id:, external_id:) -> Transactions::Refund::Result`
  with `#transaction` (the refund) and `#already_invested?`. Raises `ActiveRecord::RecordNotFound`
  (not this user's), `Transactions::NotRefundable`, `Transactions::IdempotencyConflict`.

## Investing
- `Market::MockPriceFeed.new.current_price_cents(symbol, as_of: Date.current) -> Integer`;
  raises `Market::MissingPriceError`.
- `Sweeps::Process.call(user:, price_feed: Market::MockPriceFeed.new, include_current_week: false) -> Sweep | nil`
  Invests pending round-ups from finished weeks into `user.etf_symbol`.
- `Market::MockPriceFeed#price_series(symbol, to:) -> [[Date, cents]]`
- `Portfolios::Valuation.call(portfolio, price_feed: Market::MockPriceFeed.new, as_of: Date.current)`
  returns `total_invested_cents`, `cost_basis_cents`, `market_value_cents` (nil if any price is
  missing), `gain_cents`, `return_percent`, and `positions` (one per ETF held: `symbol`, `shares`,
  `cost_basis_cents`, `price_cents`, `market_value_cents`, `average_cost_cents`).
- `Portfolios::History.call(portfolio, from:, to:, price_feed: ...)` returns an Array of
  value objects with `date`, `value_cents`, `contributed_cents` (dates with no price are skipped).

## Display
- `money(cents, signed: false)` from `MoneyHelper`.
