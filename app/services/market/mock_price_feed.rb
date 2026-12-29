module Market
  # Reads deterministic, fictional quotes from price_points. Never invents one.
  class MockPriceFeed
    def current_price_cents(symbol, as_of: Date.current)
      PricePoint.where(symbol: symbol, priced_on: ..as_of).order(priced_on: :desc).pick(:price_cents) ||
        raise(MissingPriceError, "No price for #{symbol} on or before #{as_of}")
    end

    # All [date, price_cents] pairs up to a date, oldest first, in one query (for charts).
    def price_series(symbol, to:)
      PricePoint.where(symbol: symbol, priced_on: ..to).order(:priced_on).pluck(:priced_on, :price_cents)
    end
  end
end
