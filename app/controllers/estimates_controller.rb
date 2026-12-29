# Read-only "what could this become" page. Bad or missing values fall back to safe ones.
class EstimatesController < ApplicationController
  WEEKLY = (1..100)
  YEARS = (1..30)
  MILESTONES = [ 1, 5, 10, 15 ].freeze

  def show
    @weekly = whole_number(params[:weekly], WEEKLY, Current.user.weekly_cap_cents / 100)
    @years = whole_number(params[:years], YEARS, 15)
    @etf = Sweep::ETFS.key?(params[:etf]) ? params[:etf] : Current.user.etf_symbol
    @percent = Portfolios::Projection::ASSUMED_PERCENT.fetch(@etf)

    horizon = [ @years, MILESTONES.max ].max
    lower, middle, higher = [ -Portfolios::Projection::SPREAD, 0, Portfolios::Projection::SPREAD ].map do |shift|
      Portfolios::Projection.call(weekly_cents: @weekly * 100, years: horizon, annual_percent: @percent + shift)
    end
    @lower, @middle, @higher = [ lower, middle, higher ].map { |points| points.first(@years + 1) }
    @milestones = (MILESTONES | [ @years ]).sort.map { |year| middle.fetch(year) }
  end

  private
    def whole_number(raw, range, fallback)
      number = Integer(raw.to_s, 10, exception: false)
      number ? number.clamp(range.min, range.max) : fallback
    end
end
