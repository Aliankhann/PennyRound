require "rails_helper"

RSpec.describe "Sweep jobs" do
  let(:user) { create(:user) }

  before { create(:investing_price_point) }

  describe ProcessSweepJob do
    it "performs the sweep and is safe to run again" do
      create_pending(user, 600)

      described_class.perform_now(user.id)
      described_class.perform_now(user.id)

      expect(Sweep.sole.amount_cents).to eq(600)
      expect_ledger_reconciled
    end

    it "ignores a user that no longer exists" do
      expect { described_class.perform_now(-1) }.not_to raise_error
    end

    it "is enqueued only after the surrounding transaction commits" do
      ActiveRecord::Base.transaction do
        described_class.perform_later(user.id)
        expect(enqueued_jobs).to be_empty
      end

      expect(described_class).to have_been_enqueued.with(user.id)
    end

    it "is not enqueued when the transaction rolls back" do
      ActiveRecord::Base.transaction(requires_new: true) do
        described_class.perform_later(user.id)
        raise ActiveRecord::Rollback
      end

      expect(enqueued_jobs).to be_empty
    end

    it "retries on deadlock" do
      allow(Sweeps::Process).to receive(:call).and_raise(ActiveRecord::Deadlocked)

      expect { described_class.perform_now(user.id) }.to have_enqueued_job(described_class).with(user.id)
    end
  end

  describe WeeklyCloseJob do
    it "enqueues exactly the users with pending round-ups from a finished week" do
      due, open_week, cancelled = create_list(:user, 3)
      create_pending(due, 40)
      create_pending(due, 40)
      create_pending(open_week, 900, at: Time.current)
      create_pending(cancelled, 600).each { |r| r.update!(status: :cancelled) }

      described_class.perform_now

      expect(enqueued_jobs.map { |j| j["arguments"] }).to contain_exactly([ due.id ])
    end

    it "recovers a sweep whose enqueue was missed" do
      create_pending(user, 600)

      perform_enqueued_jobs { described_class.perform_now }

      expect(Sweep.sole.portfolio).to eq(user.portfolio)
      expect_ledger_reconciled
    end

    %w[development production].each do |env|
      it "is scheduled as a valid recurring task in #{env}" do
        options = Rails.application.config_for(:recurring, env: env).fetch(:weekly_close)

        expect(SolidQueue::RecurringTask.from_configuration("weekly_close", **options)).to be_valid
        expect(options[:class]).to eq(described_class.name)
      end
    end
  end
end
