# Service contracts (shared by all work packages)

Money is integer CAD cents. Shares are BigDecimal / decimal(24,12). Never floats.
Every mutation of financial state (record, refund, sweep, settings update) runs inside `user.with_lock`.
`Roundup#purchase` is the Transaction (not `#transaction`). `Transaction#roundup`, `Transaction#refund`.

## Ledger
- `Roundups::Calculator.call(amount_cents:, multiplier: 1) -> Integer`
- `Transactions::Record.call(user:, merchant:, amount:, category:, external_id:) -> Transaction`
  `amount` is the raw decimal String from the form. Raises `Transactions::ValidationError` (`#errors`),
  `Transactions::IdempotencyConflict`. Enqueues `ProcessSweepJob.perform_later(user.id)` after commit
  when pending >= threshold. Server sets occurred_at.
- `Transactions::Refund.call(user:, transaction_id:, external_id:) -> Transactions::Refund::Result`
  with `#transaction` (the refund) and `#already_invested?`. Raises `ActiveRecord::RecordNotFound`
  (not this user's), `Transactions::NotRefundable`, `Transactions::IdempotencyConflict`.

## Investing
- `Market::MockPriceFeed.new.current_price_cents(symbol, as_of: Date.current) -> Integer`;
  raises `Market::MissingPriceError`.
- `Sweeps::Process.call(user:, price_feed: Market::MockPriceFeed.new) -> Sweep | nil`
- `Portfolios::Valuation.call(portfolio, price_feed: Market::MockPriceFeed.new, as_of: Date.current)`
  returns a value object: `total_invested_cents` (Integer, from sweeps), `shares` (BigDecimal),
  `cost_basis_cents` (Integer), `price_cents` (Integer|nil), `market_value_cents` (Integer|nil),
  `gain_cents` (Integer|nil), `return_percent` (BigDecimal|nil), `average_cost_cents` (BigDecimal|nil).
  With no shares: value and gain 0, return and average nil. price nil only if no price data.
- `Portfolios::History.call(portfolio, from:, to:, price_feed: ...)` returns an Array of
  value objects with `date`, `value_cents`, `contributed_cents` (dates with no price are skipped).

## Display
- `money(cents, signed: false)` from `MoneyHelper`.
