# Pending balance against the threshold, for the pages that show a sweep in progress.
module SweepStatus
  extend ActiveSupport::Concern

  private
    def load_sweep_status
      @pending_cents = Current.user.roundups.pending.sum(:amount_cents)
      @threshold_cents = Current.user.sweep_threshold_cents
      @sweep_eligible = @pending_cents >= @threshold_cents
    end
end
