require "rails_helper"

RSpec.describe Portfolios::History do
  let(:user) { create(:user) }
  let(:portfolio) { user.portfolio }

  def price_on(day, cents) = create(:investing_price_point, priced_on: Date.new(2026, 1, day), price_cents: cents)

  def invest_at(time, cents)
    travel_to(time) do
      create_pending(user, cents, at: Time.current)
      Sweeps::Process.call(user: user, include_current_week: true)
    end
  end

  def history(from, to)
    described_class.call(portfolio, from: Date.new(2026, 1, from), to: Date.new(2026, 1, to))
      .map { |p| [ p.date.day, p.value_cents, p.contributed_cents ] }
  end

  it "accumulates sweeps by date, carrying prices forward and showing zero before the first investment" do
    price_on(2, 3_000)
    price_on(4, 3_200)
    invest_at(Time.zone.local(2026, 1, 3, 12), 600) # 0.2 shares
    invest_at(Time.zone.local(2026, 1, 5, 12), 640) # 0.2 shares

    expect(history(1, 5)).to eq([
      [ 1, 0, 0 ],
      [ 2, 0, 0 ],
      [ 3, 600, 600 ],
      [ 4, 640, 600 ],
      [ 5, 1_280, 1_240 ]
    ])
  end

  it "includes sweeps made before the start date" do
    price_on(2, 3_000)
    invest_at(Time.zone.local(2026, 1, 2, 12), 600)

    expect(history(8, 9)).to eq([ [ 8, 600, 600 ], [ 9, 600, 600 ] ])
  end

  it "dates a late-evening sweep in the app time zone, not UTC" do
    price_on(2, 3_000)
    invest_at(Time.zone.local(2026, 1, 3, 23, 30), 600) # already Jan 4 in UTC

    expect(history(3, 3)).to eq([ [ 3, 600, 600 ] ])
  end

  it "skips dates where a held ETF has no price yet, and is empty for a reversed range" do
    price_on(1, 3_000)
    invest_at(Time.zone.local(2026, 1, 1, 12), 600)
    PricePoint.delete_all
    price_on(3, 3_000)

    expect(history(1, 3)).to eq([ [ 3, 600, 600 ] ])
    expect(history(3, 1)).to eq([])
  end
end
