module Portfolios
  # Current position of a portfolio. Shares and cost basis come from the holding;
  # as_of only chooses which price values them.
  class Valuation
    Result = Data.define(
      :total_invested_cents, :shares, :cost_basis_cents, :price_cents,
      :market_value_cents, :gain_cents, :return_percent, :average_cost_cents
    )

    def self.call(portfolio, price_feed: Market::MockPriceFeed.new, as_of: Date.current)
      holding = portfolio.holdings.find_by(symbol: Sweep::SYMBOL)
      shares = holding&.shares || BigDecimal(0)
      cost_basis = holding&.cost_basis_cents || 0
      price = price_or_nil(price_feed, as_of)

      market_value =
        if shares.zero?
          0
        elsif price
          (shares * price).round(0, BigDecimal::ROUND_HALF_UP).to_i
        end
      gain = market_value && market_value - cost_basis

      Result.new(
        total_invested_cents: portfolio.sweeps.sum(:amount_cents).to_i,
        shares: shares,
        cost_basis_cents: cost_basis,
        price_cents: price,
        market_value_cents: market_value,
        gain_cents: gain,
        return_percent: (BigDecimal(gain) * 100 / cost_basis if gain && cost_basis.positive?),
        average_cost_cents: (BigDecimal(cost_basis) / shares if shares.positive?)
      )
    end

    def self.price_or_nil(price_feed, as_of)
      price_feed.current_price_cents(Sweep::SYMBOL, as_of: as_of)
    rescue Market::MissingPriceError
      nil
    end
    private_class_method :price_or_nil
  end
end
