require "rails_helper"

RSpec.describe "Estimate", type: :request do
  let(:user) { create(:user) }

  def page = Nokogiri::HTML(response.body)

  it "requires signing in" do
    get estimate_path
    expect(response).to redirect_to(new_session_path)
  end

  it "starts from the user's weekly limit and ETF over 15 years" do
    user.update!(weekly_cap_cents: 2_000, etf_symbol: "VFV")
    sign_in(user)

    get estimate_path

    expect(page.at("#estimate_contributed").text).to eq("$15,600.00")
    expect(response.body).to include("in VFV, at an assumed 8%", "Not financial advice")
  end

  it "takes the slider values and clamps or ignores bad ones without saving anything" do
    sign_in(user)

    get estimate_path(weekly: 10, years: 10, etf: "XBAL")
    expect(page.at("#estimate_contributed").text).to eq("$5,200.00")

    expect { get estimate_path(weekly: "999999", years: "-4", etf: "GME") }.not_to change { user.reload.attributes }
    expect(response).to have_http_status(:ok)
    expect(page.at("#estimate_contributed").text).to eq("$5,200.00") # $100 a week for 1 year
    expect(response.body).to include("in XEQT")

    get estimate_path(weekly: "abc", years: "1e9")
    expect(page.at("#estimate_contributed").text).to eq("$15,600.00")
  end
end
