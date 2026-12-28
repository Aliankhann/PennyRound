require "rails_helper"

RSpec.describe "Transactions", type: :request do
  let(:user) { create(:user) }
  let(:valid) { { merchant: "Coffee shop", amount: "4.35", category: "coffee", external_id: SecureRandom.uuid } }

  before { sign_in(user) }

  it "renders the form with a new hidden external_id each time" do
    ids = Array.new(2) do
      get new_transaction_path
      page.at("input[name='transaction[external_id]'][type='hidden']")["value"]
    end

    expect(ids.uniq.size).to eq(2)
    expect(ids).to all(match(/\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/))
  end

  it "creates a purchase and redirects with 303" do
    expect { post transactions_path, params: { transaction: valid } }.to change(user.transactions, :count).by(1)

    expect(response).to have_http_status(:see_other)
    expect(response).to redirect_to(root_path)
    expect(user.roundups.sum(:amount_cents)).to eq(65)
  end

  it "does not duplicate a resubmitted form" do
    2.times { post transactions_path, params: { transaction: valid } }

    expect(user.transactions.count).to eq(1)
    expect(response).to have_http_status(:see_other)
  end

  it "ignores attributes a user may not set" do
    other = create(:user)
    post transactions_path, params: { transaction: valid.merge(
      user_id: other.id, kind: "refund", amount_cents: 1, occurred_at: "2000-01-01",
      sweep_id: 1, roundup: { amount_cents: 500 }, roundup_amount_cents: 500
    ) }

    expect(other.transactions).to be_empty
    expect(user.transactions.sole).to have_attributes(kind: "purchase", amount_cents: 435)
    expect(user.transactions.sole.occurred_at).to be_within(1.minute).of(Time.current)
    expect(user.roundups.sole).to have_attributes(amount_cents: 65, sweep_id: nil, status: "pending")
  end

  it "renders 422 with the errors and the submitted values for invalid input" do
    [ { amount: "-1" }, { amount: "1.234" }, { amount: "0" }, { merchant: "" }, { category: "nope" }, { external_id: "" } ].each do |bad|
      expect { post transactions_path, params: { transaction: valid.merge(bad) } }.not_to change(Transaction, :count)
      expect(response).to have_http_status(:unprocessable_content), bad.to_s
      expect(page.at("#error_summary")).to be_present
      expect(page.at("#transaction_merchant")["value"].to_s).to eq(bad.fetch(:merchant, "Coffee shop"))
    end
  end

  it "renders 422 when a key is reused with a different payload" do
    post transactions_path, params: { transaction: valid }
    expect { post transactions_path, params: { transaction: valid.merge(amount: "9.99") } }.not_to change(Transaction, :count)

    expect(response).to have_http_status(:unprocessable_content)
    expect(page.at("input[name='transaction[external_id]']")["value"]).not_to eq(valid[:external_id])
  end

  it "shows only the signed-in user's transactions" do
    create(:transaction, user: user, merchant: "My bakery")
    create(:transaction, merchant: "Someone else")

    [ transactions_path, root_path ].each do |path|
      get path
      expect(response.body).to include("My bakery")
      expect(response.body).not_to include("Someone else")
    end
  end

  it "bounds the feed and paginates" do
    30.times { |i| create(:transaction, user: user, merchant: "Shop #{i}", occurred_at: i.hours.ago) }

    get transactions_path
    expect(page.css("li[id^=transaction_]").size).to eq(25)
    get transactions_path(page: 2)
    expect(page.css("li[id^=transaction_]").size).to eq(5)
    get transactions_path(page: "99999999999999999999")
    expect(response).to have_http_status(:ok)
  end

  it "loads round-ups and refunds without a query per row" do
    count = lambda do
      queries = 0
      counter = ->(*, payload) { queries += 1 unless payload[:name].in?([ "SCHEMA", "TRANSACTION" ]) || payload[:cached] }
      ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { get transactions_path }
      queries
    end
    create(:roundup, purchase: create(:transaction, user: user))
    few = count.call
    5.times { create(:roundup, purchase: create(:transaction, user: user)) }

    expect(count.call).to eq(few)
  end

  describe "refunds" do
    let!(:purchase) do
      Transactions::Record.call(user: user, merchant: "Lunch", amount: "12.30", category: "dining", external_id: "lunch")
    end

    it "offers a refund only for eligible purchases" do
      get transactions_path
      expect(page.css("form[action='#{refund_transaction_path(purchase)}']").size).to eq(1)

      post refund_transaction_path(purchase), params: { external_id: "r1" }
      get transactions_path
      expect(page.css("form[action$='/refund']")).to be_empty
    end

    it "refunds, cancels the pending round-up and redirects with 303" do
      expect { post refund_transaction_path(purchase), params: { external_id: "r1" } }.to change(user.transactions, :count).by(1)

      expect(response).to have_http_status(:see_other)
      expect(response).to redirect_to(transactions_path)
      expect(purchase.roundup.reload).to be_cancelled
    end

    it "discloses that an invested round-up stays invested" do
      create(:investing_price_point)
      user.update!(sweep_threshold_cents: 500)
      8.times { |i| Transactions::Record.call(user: user, merchant: "A", amount: "1.30", category: "other", external_id: "a#{i}") }
      Sweeps::Process.call(user: user)

      post refund_transaction_path(purchase), params: { external_id: "r1" }

      expect(flash[:notice]).to include("already invested")
    end

    it "renders 422 for a second refund" do
      post refund_transaction_path(purchase), params: { external_id: "r1" }
      expect { post refund_transaction_path(purchase), params: { external_id: "r2" } }.not_to change(Transaction, :count)

      expect(response).to have_http_status(:unprocessable_content)
      expect(page.at("#alert").text).to include("already been refunded")
    end

    it "returns 404 for another user's purchase and changes nothing" do
      other = create(:transaction)

      expect { post refund_transaction_path(other), params: { external_id: "r1" } }.not_to change(Transaction, :count)
      expect(response).to have_http_status(:not_found)
    end
  end
end
