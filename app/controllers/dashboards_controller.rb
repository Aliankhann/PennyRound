class DashboardsController < ApplicationController
  include SweepStatus

  CHART_DAYS = 30

  def show
    portfolio = Current.user.portfolio
    load_sweep_status
    @valuation = Portfolios::Valuation.call(portfolio)
    @history = Portfolios::History.call(portfolio, from: Date.current - (CHART_DAYS - 1), to: Date.current)
    @transactions = Current.user.transactions.recent.includes(:roundup, :refund).limit(5).to_a
  end
end
