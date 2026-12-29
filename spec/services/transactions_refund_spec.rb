require "rails_helper"

RSpec.describe Transactions::Refund do
  let(:user) { create(:user) }
  let!(:purchase) do
    Transactions::Record.call(user: user, merchant: "Lunch", amount: "12.30", category: "dining",
                              external_id: "buy-1")
  end

  def refund(**overrides)
    described_class.call(**{ user: user, transaction_id: purchase.id, external_id: "refund-1" }.merge(overrides))
  end

  def invest(roundup)
    sweep = user.portfolio.sweeps.create!(amount_cents: roundup.amount_cents, price_cents: 3000,
                                          shares: BigDecimal("0.023333333333"), executed_at: Time.current)
    roundup.update!(status: :invested, sweep: sweep)
    sweep
  end

  it "creates a negative refund and cancels the pending round-up" do
    result = refund

    expect(result.transaction).to have_attributes(kind: "refund", amount_cents: -1230, merchant: "Lunch",
                                                  category: "dining", original_transaction: purchase, user: user)
    expect(result.transaction.roundup).to be_nil
    expect(result).not_to be_already_invested
    expect(purchase.roundup.reload).to have_attributes(status: "cancelled", sweep: nil)
    expect(user.roundups.pending.sum(:amount_cents)).to eq(0)
  end

  it "keeps an invested round-up and says so" do
    sweep = invest(purchase.roundup)

    result = refund

    expect(result).to be_already_invested
    expect(purchase.roundup.reload).to have_attributes(status: "invested", sweep: sweep)
  end

  it "refunds an exact-dollar purchase that has no round-up" do
    exact = Transactions::Record.call(user: user, merchant: "Transit", amount: "15.00", category: "transit",
                                      external_id: "buy-2")

    result = refund(transaction_id: exact.id)

    expect(result.transaction.amount_cents).to eq(-1500)
    expect(result).not_to be_already_invested
  end

  it "returns the same refund when retried with the same key" do
    first = refund

    expect { expect(refund.transaction).to eq(first.transaction) }.not_to change(Transaction, :count)
  end

  it "rejects a second refund with a new key" do
    refund

    expect { refund(external_id: "refund-2") }.to raise_error(Transactions::NotRefundable)
    expect(Transaction.where(kind: "refund").count).to eq(1)
  end

  it "rejects refunding a refund" do
    refund_id = refund.transaction.id

    expect { refund(transaction_id: refund_id, external_id: "refund-2") }
      .to raise_error(Transactions::NotRefundable)
  end

  it "conflicts when the key was used by a purchase" do
    expect { refund(external_id: "buy-1") }.to raise_error(Transactions::IdempotencyConflict)
    expect(purchase.roundup.reload).to be_pending
  end

  it "conflicts when the key was used to refund a different purchase" do
    other = Transactions::Record.call(user: user, merchant: "Snack", amount: "1.50", category: "dining",
                                      external_id: "buy-2")
    refund

    expect { refund(transaction_id: other.id) }.to raise_error(Transactions::IdempotencyConflict)
    expect(other.roundup.reload).to be_pending
  end

  it "does not let another user refund the purchase" do
    intruder = create(:user)

    expect { refund(user: intruder) }.to raise_error(ActiveRecord::RecordNotFound)
    expect(Transaction.count).to eq(1)
    expect(purchase.roundup.reload).to be_pending
  end

  it "raises RecordNotFound for an unknown id" do
    expect { refund(transaction_id: "nope") }.to raise_error(ActiveRecord::RecordNotFound)
  end

  it "requires an external_id" do
    expect { refund(external_id: " ") }.to raise_error(Transactions::ValidationError)
  end

  it "rolls back the refund when cancelling the round-up fails" do
    allow_any_instance_of(Roundup).to receive(:cancelled!).and_raise(ActiveRecord::RecordInvalid)

    expect { refund }.to raise_error(ActiveRecord::RecordInvalid)
    expect(Transaction.count).to eq(1)
    expect(purchase.roundup.reload).to be_pending
  end

  it "does not enqueue a sweep" do
    expect { refund }.not_to have_enqueued_job(ProcessSweepJob)
  end
end
