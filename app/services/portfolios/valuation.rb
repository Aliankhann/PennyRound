module Portfolios
  # Current position across every ETF held. as_of only chooses which prices value them.
  class Valuation
    Position = Data.define(:symbol, :shares, :cost_basis_cents, :price_cents, :market_value_cents, :average_cost_cents)
    Result = Data.define(
      :total_invested_cents, :cost_basis_cents, :market_value_cents, :gain_cents, :return_percent, :positions
    )

    def self.call(portfolio, price_feed: Market::MockPriceFeed.new, as_of: Date.current)
      positions = portfolio.holdings.order(:symbol).map { |holding| position(holding, price_feed, as_of) }
      cost_basis = positions.sum(&:cost_basis_cents)
      # One missing price makes the total unknown; never guess it.
      market_value = positions.sum(&:market_value_cents) if positions.all?(&:market_value_cents)
      gain = market_value && market_value - cost_basis

      Result.new(
        total_invested_cents: portfolio.sweeps.sum(:amount_cents).to_i,
        cost_basis_cents: cost_basis,
        market_value_cents: market_value,
        gain_cents: gain,
        return_percent: (BigDecimal(gain) * 100 / cost_basis if gain && cost_basis.positive?),
        positions: positions
      )
    end

    def self.position(holding, price_feed, as_of)
      price = begin
        price_feed.current_price_cents(holding.symbol, as_of: as_of)
      rescue Market::MissingPriceError
        nil
      end

      Position.new(
        symbol: holding.symbol,
        shares: holding.shares,
        cost_basis_cents: holding.cost_basis_cents,
        price_cents: price,
        market_value_cents: price && (holding.shares * price).round(0, BigDecimal::ROUND_HALF_UP).to_i,
        average_cost_cents: (BigDecimal(holding.cost_basis_cents) / holding.shares if holding.shares.positive?)
      )
    end
    private_class_method :position
  end
end
