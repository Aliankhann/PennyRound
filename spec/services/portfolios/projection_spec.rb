require "rails_helper"

RSpec.describe Portfolios::Projection do
  def project(**options)
    described_class.call(weekly_cents: 2_000, years: 15, annual_percent: 7, **options)
  end

  it "adds 52 weeks of contributions a year" do
    expect(project.map(&:contributed_cents).values_at(0, 1, 10, 15)).to eq([ 0, 104_000, 1_040_000, 1_560_000 ])
  end

  it "compounds $20 a week at 7% to about $14,900 in 10 years and $27,000 in 15" do
    values = project.map(&:value_cents)

    # Ordinary annuity: payment * ((1 + i)^n - 1) / i, with i the weekly rate.
    rate = 1.07**(1.0 / 52) - 1
    [ 10, 15 ].each do |year|
      expect(values[year]).to be_within(1).of((2_000 * ((1 + rate)**(52 * year) - 1) / rate).round)
    end
    expect(values[10]).to be_within(10_000).of(1_486_000)
    expect(values[15]).to be_within(10_000).of(2_702_000)
  end

  it "is just the contributions at 0%" do
    expect(project(annual_percent: 0).map(&:value_cents)).to eq(project.map(&:contributed_cents))
  end
end
