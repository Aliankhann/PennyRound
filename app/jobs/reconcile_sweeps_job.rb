# Covers the gap between committing a purchase and enqueueing its sweep job:
# finds every user still at or over their threshold and enqueues them again.
# Duplicates are harmless because Sweeps::Process re-checks under the lock.
class ReconcileSweepsJob < ApplicationJob
  queue_as :default

  def perform
    eligible_user_ids.each { |user_id| ProcessSweepJob.perform_later(user_id) }
  end

  private
    def eligible_user_ids
      User.joins(:roundups)
        .merge(Roundup.pending)
        .group(:id)
        .having("SUM(roundups.amount_cents) >= users.sweep_threshold_cents")
        .pluck(:id)
    end
end
