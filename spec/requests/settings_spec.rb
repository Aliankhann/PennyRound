require "rails_helper"

RSpec.describe "Settings", type: :request do
  let(:user) { create(:user) }

  before { sign_in(user) }

  it "shows the multiplier examples, weekly limit and ETF choices" do
    get settings_path

    expect(response.body).to include("$0.65", "$1.30", "$1.95", "Weekly limit", "XEQT", "VFV", "XBAL")
  end

  it "updates only the signed-in account, whatever else is sent" do
    other = create(:user)

    patch settings_path, params: { id: other.id, user: { id: other.id, roundup_multiplier: "3", weekly_cap_cents: 1, email_address: "x@example.com" } }

    expect(response).to have_http_status(:see_other)
    expect(response).to redirect_to(settings_path)
    expect(user.reload).to have_attributes(roundup_multiplier: 3, weekly_cap_cents: 2000)
    expect(user.email_address).not_to eq("x@example.com")
    expect(other.reload.roundup_multiplier).to eq(1)
  end

  it "saves a weekly limit and ETF" do
    patch settings_path, params: { user: { weekly_cap_dollars: "15", etf_symbol: "VFV" } }

    expect(user.reload).to have_attributes(weekly_cap_cents: 1_500, etf_symbol: "VFV")
  end

  it "rejects a bad limit or ETF without saving anything" do
    [ { weekly_cap_dollars: "0" }, { weekly_cap_dollars: "101" }, { weekly_cap_dollars: "1.5" }, { etf_symbol: "GME" } ].each do |bad|
      patch settings_path, params: { user: { roundup_multiplier: "2", **bad } }
      expect(response).to have_http_status(:unprocessable_content), bad.inspect
      expect(user.reload).to have_attributes(roundup_multiplier: 1, weekly_cap_cents: 2_000, etf_symbol: "XEQT")
    end
  end

  it "renders 422 for a multiplier outside 1, 2, 3" do
    [ "5", "2.5", "abc", "" ].each do |value|
      patch settings_path, params: { user: { roundup_multiplier: value } }
      expect(response).to have_http_status(:unprocessable_content), value.inspect
      expect(user.reload.roundup_multiplier).to eq(1)
    end
  end
end
