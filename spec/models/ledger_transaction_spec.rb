require "rails_helper"

RSpec.describe Transaction do
  # Writes that skip validations, in a savepoint so the test transaction survives the DB error.
  def db_write(&block)
    ActiveRecord::Base.transaction(requires_new: true, &block)
  end

  def insert(**overrides)
    attrs = attributes_for(:transaction).merge(user_id: user.id).merge(overrides)
    db_write { Transaction.insert!(attrs) }
  end

  let(:user) { create(:user) }
  let(:purchase) { create(:transaction, user: user) }

  it "has a valid factory for purchases and refunds" do
    expect(purchase).to be_valid
    expect(create(:transaction, :refund, user: user)).to be_valid
  end

  %i[user merchant category external_id occurred_at amount_cents].each do |field|
    it "requires #{field}" do
      record = build(:transaction, field => nil)

      expect(record).not_to be_valid
      expect(record.errors[field]).to be_present
    end
  end

  %i[merchant category external_id occurred_at amount_cents kind currency].each do |field|
    it "has a NOT NULL constraint on #{field}" do
      expect { insert(field => nil) }.to raise_error(ActiveRecord::NotNullViolation)
    end
  end

  it "validates currency, category and kind" do
    record = build(:transaction, currency: "USD", category: "yachts", kind: "transfer")

    expect(record).not_to be_valid
    expect(record.errors.attribute_names).to include(:currency, :category, :kind)
  end

  it "accepts a well-formed raw insert, so the rejections below are meaningful" do
    expect { insert }.to change(described_class, :count).by(1)
  end

  it "rejects a non-CAD currency in the database" do
    expect { insert(currency: "USD") }.to raise_error(ActiveRecord::StatementInvalid, /transactions_currency_cad/)
  end

  {
    "a negative purchase" => -> { { kind: "purchase", amount_cents: -1 } },
    "a zero purchase" => -> { { kind: "purchase", amount_cents: 0 } },
    "a purchase with an original" => -> { { original_transaction_id: purchase.id } },
    "a positive refund" => -> { { kind: "refund", amount_cents: 1, original_transaction_id: purchase.id } },
    "a refund without an original" => -> { { kind: "refund", amount_cents: -1 } },
    "an unknown kind" => -> { { kind: "transfer" } }
  }.each do |label, attrs|
    it "rejects #{label} in the database" do
      expect { insert(**instance_exec(&attrs)) }
        .to raise_error(ActiveRecord::StatementInvalid, /transactions_kind_sign_reference/)
    end
  end

  it "enforces unique external_id per user in model and database" do
    expect(build(:transaction, user: user, external_id: purchase.external_id)).not_to be_valid
    expect { insert(external_id: purchase.external_id) }.to raise_error(ActiveRecord::RecordNotUnique)
    expect(create(:transaction, external_id: purchase.external_id)).to be_persisted
  end

  it "allows only one refund per purchase in the database" do
    create(:transaction, :refund, user: user, original_transaction: purchase)

    expect { insert(kind: "refund", amount_cents: -435, original_transaction_id: purchase.id) }
      .to raise_error(ActiveRecord::RecordNotUnique)
  end

  it "has foreign keys to the user and the original transaction" do
    expect { insert(user_id: 0) }.to raise_error(ActiveRecord::InvalidForeignKey)
    expect { insert(kind: "refund", amount_cents: -1, original_transaction_id: 0) }
      .to raise_error(ActiveRecord::InvalidForeignKey)
  end

  it "will not be deleted out from under its refund or round-up" do
    create(:roundup, purchase: purchase)

    expect { purchase.destroy }.to raise_error(ActiveRecord::DeleteRestrictionError)
    expect { db_write { purchase.delete } }.to raise_error(ActiveRecord::InvalidForeignKey)
  end

  it "keeps a user with history from being deleted" do
    purchase

    expect { user.destroy }.to raise_error(ActiveRecord::DeleteRestrictionError)
  end
end
