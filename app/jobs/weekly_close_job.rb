# Finds users with pending round-ups from a finished week and enqueues their sweep.
# Running often rather than once on Monday means a missed run is picked up by the next;
# duplicates are harmless because Sweeps::Process re-checks under the lock.
class WeeklyCloseJob < ApplicationJob
  queue_as :default

  def perform
    User.joins(:roundups)
      .merge(Roundup.pending)
      .where(transactions: { occurred_at: ...Time.current.beginning_of_week })
      .distinct.pluck(:id)
      .each { |user_id| ProcessSweepJob.perform_later(user_id) }
  end
end
