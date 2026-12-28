require "rails_helper"

RSpec.describe "Dashboard and portfolio", type: :request do
  let(:user) { create(:user) }

  before { sign_in(user) }

  def record(amount, id, to: user)
    Transactions::Record.call(user: to, merchant: "Cafe", amount: amount, category: "coffee", external_id: id)
  end

  it "shows empty states before anything happens" do
    get root_path
    expect(response.body).to include("No purchases yet", "Your chart appears after the first sweep")
    expect(page.at("[data-poll-target='marker']")).to be_nil

    get portfolio_path
    expect(response.body).to include("No sweeps yet", "N/A")
  end

  it "marks the page for polling only while a sweep is eligible" do
    create(:investing_price_point)
    5.times { |i| record("1.01", "p#{i}") } # 495 cents

    get root_path
    expect(page.at("[data-poll-target='marker']")).to be_nil

    record("1.01", "p5") # 594 cents
    [ root_path, transactions_path, portfolio_path ].each do |path|
      get path
      expect(page.at("[data-poll-target='marker']").text).to include("Sweep processing")
    end

    Sweeps::Process.call(user: user)
    get root_path
    expect(page.at("[data-poll-target='marker']")).to be_nil
    expect(page.at("#total_invested").text).to eq("$5.94")
    expect(page.at("[data-controller='chart']")["data-chart-series-value"]).to include("Portfolio value", "5.94")

    get portfolio_path
    expect(page.at("#shares").text).to eq("0.198000")
    expect(response.body).to include("6 round-ups", "$30.00")
  end

  it "does not show another user's portfolio" do
    create(:investing_price_point)
    other = create(:user)
    6.times { |i| record("1.01", "o#{i}", to: other) }
    Sweeps::Process.call(user: other)

    get portfolio_path
    expect(response.body).to include("No sweeps yet")
    get root_path
    expect(page.at("#total_invested").text).to eq("$0.00")
  end

  it "says so when there is no price instead of inventing one" do
    create(:investing_price_point)
    6.times { |i| record("1.01", "p#{i}") }
    Sweeps::Process.call(user: user)
    PricePoint.delete_all

    [ root_path, portfolio_path ].each do |path|
      get path
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("No simulated price is available")
    end
  end
end
