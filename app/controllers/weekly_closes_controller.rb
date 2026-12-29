# Demo control: close the current week now instead of waiting for Monday.
class WeeklyClosesController < ApplicationController
  def create
    sweep = Sweeps::Process.call(user: Current.user, include_current_week: true)
    notice = sweep ? "Invested #{helpers.money(sweep.amount_cents)} into #{sweep.symbol} (simulated)." : "Nothing is waiting to be invested."
    redirect_to root_path, status: :see_other, notice: notice
  rescue Market::MissingPriceError
    redirect_to root_path, status: :see_other, alert: "No simulated price is available, so nothing was invested."
  end
end
