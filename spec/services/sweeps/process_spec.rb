require "rails_helper"

RSpec.describe Sweeps::Process do
  let(:user) { create(:user) }
  let!(:price) { create(:investing_price_point, price_cents: 3_000) }

  def sweep! = described_class.call(user: user)

  def expect_nothing_written
    expect(Sweep.count).to eq(0)
    expect(Holding.count).to eq(0)
    expect(Roundup.where.not(status: "pending")).to be_empty
  end

  it "does nothing at 499 cents" do
    create_pending(user, 499)

    expect(sweep!).to be_nil
    expect_nothing_written
  end

  it "does nothing with no round-ups" do
    expect(sweep!).to be_nil
  end

  [ 500, 501 ].each do |total|
    it "invests all pending round-ups at #{total} cents" do
      roundups = create_pending(user, total)

      sweep = sweep!

      expect(sweep).to have_attributes(symbol: "XEQT", amount_cents: total, price_cents: 3_000,
        shares: (total.to_d / 3_000).round(12))
      expect(roundups.map(&:reload)).to all(have_attributes(status: "invested", sweep_id: sweep.id))
      expect_ledger_reconciled
    end
  end

  it "rounds shares half-up to 12 places and records cost basis" do
    create_pending(user, 520)

    travel_to(Time.zone.local(2026, 3, 1, 10)) do
      create(:investing_price_point, priced_on: Date.current, price_cents: 3_000)
      expect(sweep!).to have_attributes(shares: BigDecimal("0.173333333333"), executed_at: Time.current)
    end
    expect(user.portfolio.holdings.sole).to have_attributes(shares: BigDecimal("0.173333333333"), cost_basis_cents: 520)
  end

  it "accumulates the holding across multiple sweeps at different prices" do
    create_pending(user, 520)
    sweep!
    price.update!(price_cents: 3_200)
    create_pending(user, 1_080)
    sweep!

    expect(user.portfolio.sweeps.chronological.pluck(:shares)).to eq([ BigDecimal("0.173333333333"), BigDecimal("0.3375") ])
    expect(user.portfolio.holdings.sole).to have_attributes(shares: BigDecimal("0.510833333333"), cost_basis_cents: 1_600)
    expect_ledger_reconciled
  end

  it "excludes cancelled round-ups from the total and the sweep" do
    cancelled = create_pending(user, 99).sole
    cancelled.update!(status: :cancelled)
    create_pending(user, 499)

    expect(sweep!).to be_nil

    create_pending(user, 1)
    expect(sweep!.amount_cents).to eq(500)
    expect(cancelled.reload).to have_attributes(status: "cancelled", sweep_id: nil)
    expect_ledger_reconciled
  end

  it "creates no duplicate when run again" do
    create_pending(user, 600)
    sweep!

    expect { expect(sweep!).to be_nil }.not_to change { [ Sweep.count, Holding.sole.attributes ] }
    expect_ledger_reconciled
  end

  it "only touches the given user's round-ups" do
    other = create(:user)
    others = create_pending(other, 600)
    create_pending(user, 500)

    expect(sweep!.amount_cents).to eq(500)
    expect(others.map(&:reload)).to all(be_pending)
    expect_ledger_reconciled
  end

  describe "rollback" do
    before { create_pending(user, 600) }

    it "writes nothing when there is no price" do
      price.destroy!

      expect { sweep! }.to raise_error(Market::MissingPriceError)
      expect_nothing_written
    end

    [ 0, -1, nil ].each do |bad_price|
      it "writes nothing when the feed returns #{bad_price.inspect}" do
        feed = instance_double(Market::MockPriceFeed, current_price_cents: bad_price)

        expect { described_class.call(user: user, price_feed: feed) }.to raise_error(ArgumentError)
        expect_nothing_written
      end
    end

    it "undoes the sweep and holding when the last round-up fails to save" do
      last_id = user.roundups.maximum(:id)
      allow_any_instance_of(Roundup).to receive(:update!).and_wrap_original do |original, *args, **kwargs|
        raise ActiveRecord::RecordInvalid if original.receiver.id == last_id
        original.call(*args, **kwargs)
      end

      expect { sweep! }.to raise_error(ActiveRecord::RecordInvalid)
      expect_nothing_written
    end
  end
end
