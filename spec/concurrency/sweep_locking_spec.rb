require "rails_helper"

# Real threads on separate connections, so data must actually be committed.
RSpec.describe "Sweep locking under concurrency" do
  self.use_transactional_tests = false

  # Holds the caller inside the sweep, after it has read the pending round-ups.
  class GatedPriceFeed
    attr_reader :entered, :gate

    def initialize
      @entered = Thread::Queue.new
      @gate = Thread::Queue.new
    end

    def current_price_cents(*, **)
      entered << true
      gate.pop # returns at once after gate.close
      3_000
    end
  end

  let(:feed) { GatedPriceFeed.new }
  let!(:user) { create(:user) }
  let!(:roundups) { create_pending(user, 500) }
  let(:threads) { [] }

  after do
    feed.gate.close
    threads.each do |thread|
      thread.join(5) || thread.kill
    rescue StandardError
      # already reported by the example through Thread#value
    end
    [ Roundup, Sweep, Holding, Transaction, Portfolio, User, PricePoint ].each(&:delete_all)
  end

  def in_thread(&block)
    thread = Thread.new do
      Thread.current.report_on_exception = false
      ActiveRecord::Base.connection_pool.with_connection(&block)
    end
    threads << thread
    thread
  end

  def wait_until
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 10
    until yield
      raise "timed out" if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
      sleep 0.01
    end
  end

  def waiting_on_a_lock?
    # uncached: the query cache would repeat the first answer forever.
    ActiveRecord::Base.uncached do
      ActiveRecord::Base.lease_connection.select_value(<<~SQL).positive?
        SELECT count(*) FROM pg_stat_activity
        WHERE datname = current_database() AND wait_event_type = 'Lock'
      SQL
    end
  end

  def sweep_in_thread = in_thread { Sweeps::Process.call(user: User.find(user.id), price_feed: feed) }

  # Transactions::Refund is a separate work package. This stands in for the part
  # that matters here: take the user lock, cancel the round-up only if pending.
  # Returns the status the refund saw.
  def refund(roundup, while_locked: -> { })
    User.find(user.id).with_lock do
      current = Roundup.find(roundup.id)
      seen = current.status
      current.update!(status: :cancelled) if current.pending?
      while_locked.call
      seen
    end
  end

  it "records one sweep when two workers race on the same user" do
    # Give the user an existing holding first. On a first-ever sweep the unique
    # index on holdings would also stop the duplicate and hide a missing lock.
    Sweeps::Process.call(user: User.find(user.id), price_feed: instance_double(Market::MockPriceFeed, current_price_cents: 3_000))
    create_pending(user, 500)

    first = sweep_in_thread
    wait_until { feed.entered.size == 1 }
    second = sweep_in_thread
    # With the lock the second worker blocks; without it, it reaches the feed too.
    wait_until { waiting_on_a_lock? || feed.entered.size == 2 || !second.alive? }
    feed.gate.close

    results = [ first, second ].map(&:value)

    expect(results.compact.size).to eq(1)
    expect(Sweep.count).to eq(2) # the earlier one plus exactly one new one
    expect(Holding.sole.cost_basis_cents).to eq(1_000)
    expect_ledger_reconciled
  end

  it "keeps a round-up invested when the sweep gets the lock before a refund" do
    sweeper = sweep_in_thread
    wait_until { feed.entered.size == 1 }
    refunder = in_thread { refund(roundups.first) }
    wait_until { waiting_on_a_lock? || !refunder.alive? }
    feed.gate.close
    sweeper.value

    expect(refunder.value).to eq("invested") # the refund waited, then saw the sweep
    expect(roundups.first.reload).to be_invested
    expect_ledger_reconciled
  end

  it "does not invest a round-up when a refund gets the lock before the sweep" do
    refund_holds_lock = Thread::Queue.new
    release_refund = Thread::Queue.new
    refunder = in_thread do
      refund(roundups.first, while_locked: -> { refund_holds_lock << true; release_refund.pop })
    end
    refund_holds_lock.pop(timeout: 10) or raise "refund never took the lock"
    feed.gate.close
    sweeper = sweep_in_thread
    wait_until { waiting_on_a_lock? || !sweeper.alive? }
    release_refund.close
    refunder.value

    expect(sweeper.value).to be_nil
    expect(roundups.first.reload).to be_cancelled
    expect(Sweep.count).to eq(0)
    expect_ledger_reconciled
  end
end
