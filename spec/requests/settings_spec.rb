require "rails_helper"

RSpec.describe "Settings", type: :request do
  let(:user) { create(:user) }

  before { sign_in(user) }

  it "shows the multiplier examples and the fixed threshold" do
    get settings_path

    expect(response.body).to include("$0.65", "$1.30", "$1.95", "$5.00")
  end

  it "updates only the signed-in account, whatever else is sent" do
    other = create(:user)

    patch settings_path, params: { id: other.id, user: { id: other.id, roundup_multiplier: "3", sweep_threshold_cents: 1, email_address: "x@example.com" } }

    expect(response).to have_http_status(:see_other)
    expect(response).to redirect_to(settings_path)
    expect(user.reload).to have_attributes(roundup_multiplier: 3, sweep_threshold_cents: 500)
    expect(user.email_address).not_to eq("x@example.com")
    expect(other.reload.roundup_multiplier).to eq(1)
  end

  it "renders 422 for a multiplier outside 1, 2, 3" do
    [ "5", "2.5", "abc", "" ].each do |value|
      patch settings_path, params: { user: { roundup_multiplier: value } }
      expect(response).to have_http_status(:unprocessable_content), value.inspect
      expect(user.reload.roundup_multiplier).to eq(1)
    end
  end
end
