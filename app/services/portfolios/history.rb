module Portfolios
  # Daily "portfolio value" against cumulative contributions, for charting.
  # Built from sweeps (not the holdings) so each date only sees what existed then.
  class History
    Point = Data.define(:date, :value_cents, :contributed_cents)

    def self.call(portfolio, from:, to:, price_feed: Market::MockPriceFeed.new)
      sweeps = portfolio.sweeps.chronological.to_a
      prices = sweeps.map(&:symbol).uniq.index_with { |symbol| price_feed.price_series(symbol, to: to) }
      latest = {}
      shares = Hash.new(BigDecimal(0))
      contributed = 0

      (from..to).filter_map do |date|
        # executed_at is in the app time zone, so to_date is the local trade date.
        while sweeps.any? && sweeps.first.executed_at.to_date <= date
          sweep = sweeps.shift
          shares[sweep.symbol] += sweep.shares
          contributed += sweep.amount_cents
        end
        prices.each do |symbol, series|
          latest[symbol] = series.shift.last while series.any? && series.first.first <= date
        end
        next unless shares.keys.all? { |symbol| latest[symbol] }

        value = shares.sum(BigDecimal(0)) { |symbol, held| held * latest[symbol] }
        Point.new(date: date, value_cents: value.round(0, BigDecimal::ROUND_HALF_UP).to_i, contributed_cents: contributed)
      end
    end
  end
end
