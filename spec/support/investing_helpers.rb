module InvestingHelpers
  # Creates pending round-ups adding up to exactly total_cents (each at most 99).
  def create_pending(user, total_cents, at: 1.week.ago)
    full, rest = total_cents.divmod(99)
    ([ 99 ] * full + [ rest ]).reject(&:zero?).map do |cents|
      FactoryBot.create(:investing_roundup, base_amount_cents: cents,
        purchase: FactoryBot.create(:investing_purchase, user: user, amount_cents: 500 - cents, occurred_at: at))
    end
  end

  # Ledger invariants from the spec, checked across the whole database.
  def expect_ledger_reconciled
    Sweep.find_each do |sweep|
      expect(sweep.roundups.sum(:amount_cents)).to eq(sweep.amount_cents)
      expect(sweep.roundups.map { |r| r.purchase.user_id }.uniq).to eq([ sweep.portfolio.user_id ])
    end

    Portfolio.find_each do |portfolio|
      sweeps = portfolio.sweeps.group(:symbol)
      expect(portfolio.holdings.pluck(:symbol, :cost_basis_cents).to_h).to eq(sweeps.sum(:amount_cents).transform_values(&:to_i))
      expect(portfolio.holdings.pluck(:symbol, :shares).to_h).to eq(sweeps.sum(:shares))
    end

    expect(Roundup.where(status: "invested", sweep_id: nil)).to be_empty
  end
end

RSpec.configure { |config| config.include InvestingHelpers }
