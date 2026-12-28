module Market
  # Reads deterministic, fictional quotes from price_points. Never invents one.
  class MockPriceFeed
    def current_price_cents(symbol, as_of: Date.current)
      PricePoint.where(symbol: symbol, priced_on: ..as_of).order(priced_on: :desc).pick(:price_cents) ||
        raise(MissingPriceError, "No price for #{symbol} on or before #{as_of}")
    end
  end
end
