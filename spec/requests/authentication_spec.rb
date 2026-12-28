require "rails_helper"

RSpec.describe "Authentication", type: :request do
  let(:user) { create(:user) }

  it "redirects every protected page and action to sign in" do
    purchase = create(:transaction, user: user)

    [
      [ :get, root_path ], [ :get, transactions_path ], [ :get, new_transaction_path ],
      [ :post, transactions_path ], [ :post, refund_transaction_path(purchase) ],
      [ :get, portfolio_path ], [ :get, settings_path ], [ :patch, settings_path ]
    ].each do |verb, path|
      expect { send(verb, path) }.not_to change(Transaction, :count)
      expect(response).to redirect_to(new_session_path), "#{verb} #{path}"
    end
  end

  it "registers, creates a portfolio and signs the user in with a 303" do
    expect {
      post registration_path, params: { user: { email_address: "new@example.com", password: "password123", password_confirmation: "password123" } }
    }.to change(User, :count).by(1).and change(Portfolio, :count).by(1)

    expect(response).to have_http_status(:see_other)
    follow_redirect!
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Dashboard", "Simulated data")
  end

  it "ignores attributes a visitor may not set at registration" do
    post registration_path, params: { user: { email_address: "new@example.com", password: "password123", roundup_multiplier: 3, sweep_threshold_cents: 1 } }

    expect(User.find_by!(email_address: "new@example.com")).to have_attributes(roundup_multiplier: 1, sweep_threshold_cents: 500)
  end

  it "renders 422 for an invalid or duplicate registration" do
    user
    [
      { email_address: "bad", password: "short" },
      { email_address: user.email_address, password: "password123" },
      { email_address: "other@example.com", password: "password123", password_confirmation: "different1" }
    ].each do |attributes|
      expect { post registration_path, params: { user: attributes } }.not_to change(User, :count)
      expect(response).to have_http_status(:unprocessable_content)
      expect(page.at("#error_summary")).to be_present
    end
  end

  it "rate limits registration" do
    allow(ActionController::Base.cache_store).to receive(:increment).and_return(11)

    expect {
      post registration_path, params: { user: { email_address: "new@example.com", password: "password123" } }
    }.not_to change(User, :count)
    expect(response).to redirect_to(new_registration_path)
  end

  it "signs in with a 303 and out again" do
    sign_in(user)
    expect(response).to have_http_status(:see_other)
    expect(response).to redirect_to(root_url)

    delete session_path
    expect(response).to have_http_status(:see_other)
    get root_path
    expect(response).to redirect_to(new_session_path)
  end

  it "returns 422 for wrong or missing credentials" do
    [ { email_address: user.email_address, password: "wrong-password" }, {} ].each do |credentials|
      post session_path, params: credentials
      expect(response).to have_http_status(:unprocessable_content)
    end
  end

  it "returns to the requested page after signing in, but never to a POST path" do
    get portfolio_path
    sign_in(user)
    expect(response).to redirect_to(portfolio_url)

    delete session_path
    post transactions_path
    sign_in(user)
    expect(response).to redirect_to(root_url)
  end

  it "sends a content security policy whose nonce covers the importmap scripts" do
    get new_session_path

    policy = response.headers["Content-Security-Policy"]
    nonce = policy[/script-src 'self' 'nonce-([^']+)'/, 1]
    expect(nonce).to be_present
    expect(page.css("script").map { |script| script["nonce"] }.uniq).to eq([ nonce ])
  end
end
