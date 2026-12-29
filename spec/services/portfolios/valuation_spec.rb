require "rails_helper"

RSpec.describe Portfolios::Valuation do
  let(:user) { create(:user) }
  let(:portfolio) { user.portfolio }
  let!(:price) { create(:investing_price_point, price_cents: 3_000) }

  def invest(cents, at:)
    price.update!(price_cents: at)
    create_pending(user, cents)
    Sweeps::Process.call(user: user)
  end

  def quote(cents) = instance_double(Market::MockPriceFeed, current_price_cents: cents)

  it "matches the worked example from the spec" do
    invest(520, at: 3_000)
    invest(1_080, at: 3_200)

    result = described_class.call(portfolio, price_feed: quote(3_300))

    expect(result).to have_attributes(total_invested_cents: 1_600, cost_basis_cents: 1_600,
      market_value_cents: 1_686, gain_cents: 86)
    expect(result.positions.sole).to have_attributes(symbol: "XEQT", shares: BigDecimal("0.510833333333"), price_cents: 3_300)
    expect(result.return_percent.round(2)).to eq(BigDecimal("5.38"))
    expect(result.positions.sole.average_cost_cents.round).to eq(3_132)
    expect(result.return_percent).to be_a(BigDecimal)
    expect_ledger_reconciled
  end

  it "reports a loss" do
    invest(600, at: 3_000)

    expect(described_class.call(portfolio, price_feed: quote(1_500))).to have_attributes(
      market_value_cents: 300, gain_cents: -300, return_percent: BigDecimal("-50"))
  end

  it "rounds market value half-up" do
    invest(500, at: 1_000) # 0.5 shares

    expect(described_class.call(portfolio, price_feed: quote(1_001)).market_value_cents).to eq(501)
  end

  it "excludes pending round-ups" do
    create_pending(user, 499)

    expect(described_class.call(portfolio)).to have_attributes(total_invested_cents: 0, cost_basis_cents: 0,
      market_value_cents: 0, gain_cents: 0, return_percent: nil, positions: [])
  end

  it "adds up several ETFs" do
    create(:investing_price_point, symbol: "VFV", price_cents: 15_000)
    invest(600, at: 3_000)
    user.update!(etf_symbol: "VFV")
    create_pending(user, 300)
    Sweeps::Process.call(user: user)

    result = described_class.call(portfolio)

    expect(result).to have_attributes(cost_basis_cents: 900, market_value_cents: 900)
    expect(result.positions.map(&:symbol)).to eq([ "VFV", "XEQT" ])
    expect_ledger_reconciled
  end

  it "uses as_of to choose the price" do
    invest(600, at: 3_000)
    create(:investing_price_point, priced_on: Date.current - 10, price_cents: 6_000)

    expect(described_class.call(portfolio, as_of: Date.current - 5).market_value_cents).to eq(1_200)
  end

  it "has no value or gain when shares exist but no price does" do
    invest(600, at: 3_000)
    price.destroy!

    result = described_class.call(portfolio)

    expect(result).to have_attributes(market_value_cents: nil, gain_cents: nil, return_percent: nil, cost_basis_cents: 600)
    expect(result.positions.sole).to have_attributes(price_cents: nil, average_cost_cents: BigDecimal("3000"))
  end

  it "shows zero, not nil, for an empty portfolio with no price data" do
    price.destroy!

    expect(described_class.call(portfolio)).to have_attributes(market_value_cents: 0, gain_cents: 0)
  end
end
