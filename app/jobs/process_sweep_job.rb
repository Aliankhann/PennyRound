class ProcessSweepJob < ApplicationJob
  queue_as :default
  self.enqueue_after_transaction_commit = true
  retry_on ActiveRecord::Deadlocked, wait: :polynomially_longer, attempts: 5

  def perform(user_id)
    user = User.find_by(id: user_id)
    Sweeps::Process.call(user: user) if user
  end
end
