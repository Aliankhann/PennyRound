require "rails_helper"

RSpec.describe Demo::Seed do
  let(:anchor) { Date.new(2026, 3, 20) } # spans a DST change

  before { travel_to Time.zone.local(2026, 3, 20, 12) }

  def seed(**options)
    described_class.call(email: "demo@example.com", password: "password123", anchor_date: anchor, **options)
  end

  def counts
    [ User, Portfolio, Transaction, Roundup, Sweep, Holding, PricePoint ].map(&:count)
  end

  it "produces the state in the spec's demo table" do
    user = seed.user
    portfolio = user.portfolio
    holding = portfolio.holdings.sole
    price = PricePoint.where(symbol: "XEQT", priced_on: ..anchor).order(:priced_on).last.price_cents
    value = (holding.shares * price).round(0, BigDecimal::ROUND_HALF_UP).to_i

    expect(portfolio.sweeps.count).to eq(24)
    expect(portfolio.sweeps.sum(:amount_cents)).to eq(12_000)
    expect(holding.shares).to eq(BigDecimal("4.000000000008"))
    expect(holding.cost_basis_cents).to eq(12_000)
    expect(price).to eq(3_240)
    expect(value).to eq(12_960)
    expect(value - holding.cost_basis_cents).to eq(960)
    expect(BigDecimal(value - 12_000) / 12_000 * 100).to eq(8)
    expect(user.roundups.pending.order(:id).pluck(:amount_cents)).to eq([ 99, 99, 99, 99, 69 ])
  end

  it "reconciles every sweep with ten source round-ups" do
    user = seed.user

    user.portfolio.sweeps.each do |sweep|
      expect(sweep.roundups.count).to eq(10)
      expect(sweep.roundups.sum(:amount_cents)).to eq(sweep.amount_cents)
      expect(sweep.price_cents).to eq(3_000)
    end
    expect(user.portfolio.sweeps.sum(:shares)).to eq(user.portfolio.holdings.sole.shares)
  end

  it "writes daily prices: flat while buying, then six points ending at the current price" do
    user = seed.user
    prices = PricePoint.where(symbol: "XEQT").order(:priced_on).pluck(:priced_on, :price_cents)

    expect(prices.map(&:first)).to eq((prices.first.first..anchor).to_a)
    expect(prices.map(&:last)[0...-6]).to all(eq(3_000))
    expect(prices.map(&:last).last(6)).to eq(described_class::TREND_CENTS)
    expect(user.portfolio.sweeps.maximum(:executed_at).to_date).to be <= anchor - 6
    expect(PricePoint.where(symbol: %w[VFV XBAL]).distinct.count(:symbol)).to eq(2)
  end

  it "puts the pending purchases in the open week" do
    user = seed.user

    expect(user.round_up_cents_this_week).to eq(465)
  end

  it "uses fixed external ids and no future timestamps" do
    travel_to Time.zone.local(2026, 3, 20, 0, 1)
    user = seed.user

    expect(user.transactions.count).to eq(245)
    expect(user.transactions.pluck(:external_id)).to include("demo-seed:sweep:01:purchase:01", "demo-seed:pending:5")
    expect(user.transactions.maximum(:occurred_at)).to be < Time.current
    expect(user.portfolio.sweeps.maximum(:executed_at)).to be < Time.current
  end

  it "changes nothing when run again, even on a later date" do
    seed
    before = counts
    travel 10.days

    expect(seed(anchor_date: Date.current).status).to eq(:existing)
    expect(counts).to eq(before)
  end

  it "keeps purchases made after seeding" do
    user = seed.user
    user.transactions.create!(kind: "purchase", merchant: "Live demo", category: "coffee",
      amount_cents: 435, currency: "CAD", external_id: "live-1", occurred_at: Time.current)

    expect { seed }.not_to change { Transaction.count }
  end

  it "enqueues no jobs" do
    expect { seed }.not_to have_enqueued_job
  end

  it "never writes to an existing account it did not create" do
    other = create(:user, email_address: "demo@example.com")

    result = seed

    expect(result.status).to eq(:skipped)
    expect(other.transactions).to be_empty
  end

  it "without a password creates price data but no account" do
    result = seed(password: nil)

    expect(result.status).to eq(:skipped)
    expect(User.count).to eq(0)
    expect(PricePoint.group(:symbol).count.keys).to contain_exactly("XEQT", "VFV", "XBAL")
    expect { seed(password: nil) }.not_to change { PricePoint.count }
  end

  it "has no default password in production" do
    allow(Rails.env).to receive(:production?).and_return(true)

    with_env("DEMO_PASSWORD" => nil) do
      expect(described_class.call(anchor_date: anchor).status).to eq(:skipped)
    end
    expect(User.count).to eq(0)
  end

  it "rolls everything back if the data does not reconcile" do
    stub_const("Demo::Seed::EXPECTED_PENDING_CENTS", 1)

    expect { seed }.to raise_error(described_class::ReconciliationError)
    expect(counts).to all(eq(0))
  end

  it "rejects a future anchor date" do
    expect { seed(anchor_date: anchor + 1) }.to raise_error(ArgumentError)
  end

  def with_env(values)
    saved = values.keys.index_with { |key| ENV[key] }
    values.each { |key, value| ENV[key] = value }
    yield
  ensure
    saved.each { |key, value| ENV[key] = value }
  end
end
