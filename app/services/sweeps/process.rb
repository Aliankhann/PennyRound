module Sweeps
  # Invests all of a user's pending round-ups once they reach the threshold.
  # Safe to run any number of times: the pending set is re-read under the user
  # row lock, and every write commits or rolls back together.
  class Process
    def self.call(user:, price_feed: Market::MockPriceFeed.new)
      user.with_lock do
        pending = user.roundups.pending.order(:id).to_a
        total = pending.sum(&:amount_cents)
        next if total < user.sweep_threshold_cents

        price = price_feed.current_price_cents(Sweep::SYMBOL)
        raise ArgumentError, "price must be positive, got #{price.inspect}" unless price&.positive?

        shares = (total.to_d / price).round(12, BigDecimal::ROUND_HALF_UP)
        portfolio = user.portfolio
        sweep = portfolio.sweeps.create!(
          symbol: Sweep::SYMBOL, amount_cents: total, price_cents: price,
          shares: shares, executed_at: Time.current
        )

        holding = portfolio.holdings.find_or_initialize_by(symbol: Sweep::SYMBOL)
        holding.shares += shares
        holding.cost_basis_cents += total
        holding.save!

        pending.each { |roundup| roundup.update!(sweep: sweep, status: :invested) }
        sweep
      end
    end
  end
end
