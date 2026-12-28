module Portfolios
  # Daily "portfolio value" against cumulative contributions, for charting.
  # Built from sweeps (not the holding) so each date only sees what existed then.
  class History
    Point = Data.define(:date, :value_cents, :contributed_cents)

    def self.call(portfolio, from:, to:, price_feed: Market::MockPriceFeed.new)
      sweeps = portfolio.sweeps.where(symbol: Sweep::SYMBOL).chronological.to_a
      shares = BigDecimal(0)
      contributed = 0

      (from..to).filter_map do |date|
        # executed_at is in the app time zone, so to_date is the local trade date.
        while sweeps.any? && sweeps.first.executed_at.to_date <= date
          sweep = sweeps.shift
          shares += sweep.shares
          contributed += sweep.amount_cents
        end

        begin
          price = price_feed.current_price_cents(Sweep::SYMBOL, as_of: date)
        rescue Market::MissingPriceError
          next
        end

        value = (shares * price).round(0, BigDecimal::ROUND_HALF_UP).to_i
        Point.new(date: date, value_cents: value, contributed_cents: contributed)
      end
    end
  end
end
