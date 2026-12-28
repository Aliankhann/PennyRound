class PortfoliosController < ApplicationController
  include SweepStatus

  SWEEP_LIMIT = 50

  def show
    portfolio = Current.user.portfolio
    load_sweep_status
    @valuation = Portfolios::Valuation.call(portfolio)
    @sweeps = portfolio.sweeps.includes(:roundups).order(executed_at: :desc, id: :desc).limit(SWEEP_LIMIT).to_a
    @sweep_count = portfolio.sweeps.count
  end
end
