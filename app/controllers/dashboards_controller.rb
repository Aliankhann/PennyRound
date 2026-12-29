class DashboardsController < ApplicationController
  include WeeklyPool

  CHART_DAYS = 182

  def show
    portfolio = Current.user.portfolio
    load_weekly_pool
    @valuation = Portfolios::Valuation.call(portfolio)
    @history = Portfolios::History.call(portfolio, from: Date.current - (CHART_DAYS - 1), to: Date.current)
    @transactions = Current.user.transactions.recent.includes(:roundup, :refund).limit(5).to_a
  end
end
