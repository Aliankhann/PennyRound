# This week's cap usage and the amount waiting to be invested.
module WeeklyPool
  extend ActiveSupport::Concern

  private
    def load_weekly_pool
      @week_cents = Current.user.round_up_cents_this_week
      @cap_cents = Current.user.weekly_cap_cents
      @pending_cents = Current.user.roundups.pending.sum(:amount_cents)
      @etf_symbol = Current.user.etf_symbol
    end
end
