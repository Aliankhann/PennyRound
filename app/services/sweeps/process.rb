module Sweeps
  # Closes a user's pool: invests pending round-ups from finished weeks into their chosen ETF.
  # `include_current_week` is the demo's "close week now" button.
  # Safe to run any number of times: the pending set is re-read under the user
  # row lock, and every write commits or rolls back together.
  class Process
    def self.call(user:, price_feed: Market::MockPriceFeed.new, include_current_week: false)
      user.with_lock do
        scope = user.roundups.pending
        scope = scope.where(transactions: { occurred_at: ...Time.current.beginning_of_week }) unless include_current_week
        pending = scope.order(:id).to_a
        next if pending.empty?

        total = pending.sum(&:amount_cents)
        symbol = user.etf_symbol
        price = price_feed.current_price_cents(symbol)
        raise ArgumentError, "price must be positive, got #{price.inspect}" unless price&.positive?

        shares = (total.to_d / price).round(12, BigDecimal::ROUND_HALF_UP)
        portfolio = user.portfolio
        sweep = portfolio.sweeps.create!(
          symbol: symbol, amount_cents: total, price_cents: price,
          shares: shares, executed_at: Time.current
        )

        holding = portfolio.holdings.find_or_initialize_by(symbol: symbol)
        holding.shares += shares
        holding.cost_basis_cents += total
        holding.save!

        pending.each { |roundup| roundup.update!(sweep: sweep, status: :invested) }
        sweep
      end
    end
  end
end
