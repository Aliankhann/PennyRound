module Portfolios
  # "What could this add up to?" for a steady weekly amount at an assumed yearly return.
  # An illustration only: nothing here is stored, and real returns vary and can be negative.
  class Projection
    WEEKS_PER_YEAR = 52
    # Assumed average yearly returns, chosen for illustration. Not the funds' records or forecasts.
    ASSUMED_PERCENT = { "XEQT" => 7, "VFV" => 8, "XBAL" => 5 }.freeze
    SPREAD = 3 # points above and below, for the higher and lower cases

    Point = Data.define(:year, :contributed_cents, :value_cents)

    # One point per year from 0 to `years`. Money is added at the end of each week and
    # compounds weekly, at the weekly rate that equals `annual_percent` over a year.
    def self.call(weekly_cents:, years:, annual_percent:)
      weekly_rate = BigDecimal((1 + annual_percent / 100.0)**(1.0 / WEEKS_PER_YEAR) - 1, 15)
      value = BigDecimal(0)

      (0..years).map do |year|
        if year.positive?
          WEEKS_PER_YEAR.times { value = (value * (1 + weekly_rate) + weekly_cents).round(10) }
        end
        Point.new(year: year, contributed_cents: weekly_cents * WEEKS_PER_YEAR * year,
          value_cents: value.round(0, BigDecimal::ROUND_HALF_UP).to_i)
      end
    end
  end
end
