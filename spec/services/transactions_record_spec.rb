require "rails_helper"

RSpec::Matchers.define_negated_matcher :leave_unchanged, :change

RSpec.describe Transactions::Record do
  let(:user) { create(:user) }

  def record(**overrides)
    described_class.call(**{ user: user, merchant: "Coffee shop", amount: "4.35",
                             category: "coffee", external_id: "key-1" }.merge(overrides))
  end

  it "creates a purchase and its pending round-up" do
    freeze_time do
      purchase = record

      expect(purchase).to be_persisted
      expect(purchase).to have_attributes(user: user, kind: "purchase", amount_cents: 435, currency: "CAD",
                                          merchant: "Coffee shop", category: "coffee", occurred_at: Time.current)
      expect(purchase.roundup).to have_attributes(base_amount_cents: 65, multiplier: 1, amount_cents: 65,
                                                  status: "pending", sweep: nil)
    end
  end

  it "creates no round-up for an exact dollar amount" do
    expect { record(amount: "15.00") }.to change(Transaction, :count).by(1).and leave_unchanged(Roundup, :count)
  end

  it "snapshots the multiplier so later settings changes do not touch it" do
    user.update!(roundup_multiplier: 3)
    purchase = record
    user.update!(roundup_multiplier: 2)

    expect(purchase.roundup.reload).to have_attributes(base_amount_cents: 65, multiplier: 3, amount_cents: 195)
  end

  it "reads the multiplier from the database, not a stale object" do
    user
    User.find(user.id).update!(roundup_multiplier: 2)

    expect(record.roundup.multiplier).to eq(2)
  end

  { "4" => 400, "4.3" => 430, "0.01" => 1, ".50" => 50, " 4.35 " => 435, "10000.00" => 1_000_000,
    "19.99" => 1999, "0.29" => 29 }.each do |raw, cents|
    it "parses #{raw.inspect} as #{cents} cents" do
      expect(record(amount: raw).amount_cents).to eq(cents)
    end
  end

  [ "", " ", nil, 4.35, 435, [ "4.35" ], "abc", "4.355", "4.", "-4.35", "+4.35", "0", "0.00", "1e3", "NaN",
    "Infinity", "0x10", "1,000.00", "$4.35", "4.35\n5", "1_000", "٤", "10000.01", "9" * 500 ].each do |raw|
    it "rejects amount #{raw.to_s.truncate(20).inspect} (#{raw.class}) without writing" do
      expect { record(amount: raw) }
        .to raise_error(Transactions::ValidationError) { |e| expect(e.errors.join).to include("Amount") }
      expect(Transaction.count).to eq(0)
    end
  end

  it "reports every invalid field at once" do
    expect { record(merchant: " ", category: "yachts", external_id: nil, amount: "x") }
      .to raise_error(Transactions::ValidationError) { |e| expect(e.errors.size).to eq(4) }
  end

  it "rejects an over-long merchant" do
    expect { record(merchant: "a" * 101) }.to raise_error(Transactions::ValidationError)
  end

  describe "idempotency" do
    it "returns the existing transaction for a repeated external_id" do
      first = record

      expect { expect(record(amount: "4.35", merchant: " Coffee shop ")).to eq(first) }
        .to leave_unchanged(Transaction, :count).and leave_unchanged(Roundup, :count)
    end

    { amount: "4.36", merchant: "Other", category: "dining" }.each do |field, value|
      it "raises a conflict when #{field} differs, leaving the original untouched" do
        first = record

        expect { record(field => value) }.to raise_error(Transactions::IdempotencyConflict)
        expect(Transaction.count).to eq(1)
        expect(first.reload).to have_attributes(amount_cents: 435, merchant: "Coffee shop", category: "coffee")
      end
    end

    it "conflicts when the key belongs to a refund" do
      purchase = record
      Transactions::Refund.call(user: user, transaction_id: purchase.id, external_id: "key-2")

      expect { record(external_id: "key-2") }.to raise_error(Transactions::IdempotencyConflict)
    end

    it "scopes keys per user" do
      first = record
      other = record(user: create(:user))

      expect(other).not_to eq(first)
    end
  end

  it "rolls back the purchase when the round-up fails" do
    allow_any_instance_of(Transaction).to receive(:create_roundup!).and_raise(ActiveRecord::RecordInvalid)

    expect { record }.to raise_error(ActiveRecord::RecordInvalid)
    expect(Transaction.count).to eq(0)
    expect(ProcessSweepJob).not_to have_been_enqueued
  end

  describe "sweep enqueueing" do
    it "does not enqueue at 499 cents pending" do
      record(amount: "0.01", external_id: "a") # 99
      user.update!(roundup_multiplier: 2)
      record(amount: "0.01", external_id: "b") # 198
      record(amount: "0.01", external_id: "c") # 198
      record(amount: "0.98", external_id: "d") # 4

      expect(user.roundups.pending.sum(:amount_cents)).to eq(499)
      expect(ProcessSweepJob).not_to have_been_enqueued
    end

    it "enqueues once pending reaches exactly 500 cents" do
      user.update!(roundup_multiplier: 2)
      record(amount: "0.01", external_id: "a") # 198
      record(amount: "0.01", external_id: "b") # 198
      expect(ProcessSweepJob).not_to have_been_enqueued

      expect { record(amount: "0.48", external_id: "c") } # 104
        .to have_enqueued_job(ProcessSweepJob).with(user.id).exactly(:once)
    end

    it "waits for an enclosing transaction to commit" do
      user.update!(roundup_multiplier: 3)
      record(amount: "0.01", external_id: "a")

      ActiveRecord::Base.transaction do
        record(amount: "0.01", external_id: "b")
        expect(ProcessSweepJob).not_to have_been_enqueued
      end

      expect(ProcessSweepJob).to have_been_enqueued.with(user.id)
    end

    it "re-enqueues on a replay while still eligible" do
      user.update!(roundup_multiplier: 3)
      record(amount: "0.01", external_id: "a")
      record(amount: "0.01", external_id: "b")

      expect { record(amount: "0.01", external_id: "b") }.to have_enqueued_job(ProcessSweepJob).with(user.id)
    end

    it "ignores other users' pending round-ups" do
      other = create(:user, roundup_multiplier: 3)
      record(user: other, amount: "0.01", external_id: "a")

      record(amount: "0.01")

      expect(ProcessSweepJob).not_to have_been_enqueued
    end
  end
end
