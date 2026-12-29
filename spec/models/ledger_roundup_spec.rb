require "rails_helper"

RSpec.describe Roundup do
  def db_write(&block)
    ActiveRecord::Base.transaction(requires_new: true, &block)
  end

  # Eager: created inside a rolled-back savepoint it would revert to a new record.
  let!(:roundup) { create(:roundup) }
  let(:sweep) do
    roundup.purchase.user.portfolio.sweeps.create!(amount_cents: 65, price_cents: 3000,
                                                    shares: BigDecimal("0.021666666667"), executed_at: Time.current)
  end

  # Bypasses validations and callbacks.
  def force(**attrs)
    db_write { roundup.update_columns(attrs) }
  end

  it "has a valid factory and links to its purchase and user" do
    expect(roundup).to be_valid
    expect(roundup.purchase.roundup).to eq(roundup)
    expect(roundup.purchase.user.roundups).to eq([ roundup ])
  end

  {
    { base_amount_cents: 0, amount_cents: 0 } => "roundups_amount_within_product",
    { base_amount_cents: 100, amount_cents: 100 } => "roundups_base_range",
    { multiplier: 4, amount_cents: 260 } => "roundups_multiplier_allowed",
    { amount_cents: 66 } => "roundups_amount_within_product",
    { status: "refunded" } => "roundups_status_allowed",
    { status: "invested" } => "roundups_sweep_iff_invested"
  }.each do |attrs, constraint|
    it "rejects #{attrs} in the model and in the database" do
      expect(build(:roundup, **attrs)).not_to be_valid
      expect { force(**attrs) }.to raise_error(ActiveRecord::StatementInvalid, /#{constraint}/)
    end
  end

  it "accepts an amount trimmed by the weekly cap" do
    expect { force(amount_cents: 20) }.not_to raise_error
    expect(roundup.reload).to be_valid
  end

  %w[pending cancelled].each do |status|
    it "rejects a #{status} round-up with a sweep" do
      expect(build(:roundup, status: status, sweep: sweep)).not_to be_valid
      expect { force(status: status, sweep_id: sweep.id) }
        .to raise_error(ActiveRecord::StatementInvalid, /roundups_sweep_iff_invested/)
    end
  end

  it "accepts invested with a sweep" do
    expect { roundup.update!(status: :invested, sweep: sweep) }.not_to raise_error
  end

  it "allows one round-up per transaction" do
    expect { db_write { create(:roundup, purchase: roundup.purchase) } }
      .to raise_error(ActiveRecord::RecordNotUnique)
  end

  it "has foreign keys to the transaction and sweep" do
    expect { force(transaction_id: 0) }.to raise_error(ActiveRecord::InvalidForeignKey)
    expect { force(status: "invested", sweep_id: 0) }.to raise_error(ActiveRecord::InvalidForeignKey)
  end
end
