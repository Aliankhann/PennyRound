require "rails_helper"

RSpec.describe "Dashboard and portfolio", type: :request do
  let(:user) { create(:user) }

  before { sign_in(user) }

  def record(amount, id, to: user)
    Transactions::Record.call(user: to, merchant: "Cafe", amount: amount, category: "coffee", external_id: id)
  end

  it "shows empty states before anything happens" do
    get root_path
    expect(response.body).to include("No purchases yet", "Your chart appears after the first weekly investment")
    expect(response.body).not_to include("Close week now")

    get portfolio_path
    expect(response.body).to include("Nothing invested yet", "N/A")
  end

  it "closes the week on demand and shows the investment" do
    create(:investing_price_point)
    6.times { |i| record("1.01", "p#{i}") } # 594 cents

    get root_path
    expect(page.at("#pending_balance").text).to eq("$5.94")
    expect(page.at("#week_balance").text).to include("$5.94", "$20.00")

    post weekly_close_path
    expect(response).to have_http_status(:see_other)
    follow_redirect!
    expect(response.body).to include("Invested $5.94 into XEQT")
    expect(page.at("#total_invested").text).to eq("$5.94")
    expect(page.at("#pending_balance").text).to eq("$0.00")
    expect(page.at("[data-controller='chart']")["data-chart-series-value"]).to include("Portfolio value", "5.94")

    get portfolio_path
    expect(page.at("#holding_XEQT [data-role='shares']").text).to eq("0.198000")
    expect(response.body).to include("6 round-ups", "$30.00")
  end

  it "does not close or show another user's pool" do
    create(:investing_price_point)
    other = create(:user)
    record("1.01", "o", to: other)

    post weekly_close_path
    expect(other.roundups.pending.count).to eq(1)
    get portfolio_path
    expect(response.body).to include("Nothing invested yet")
  end

  it "says so when there is no price instead of inventing one" do
    create(:investing_price_point)
    record("1.01", "p")
    post weekly_close_path
    PricePoint.delete_all

    [ root_path, portfolio_path ].each do |path|
      get path
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("No simulated price is available")
    end
  end
end
