require "rails_helper"

RSpec.describe Market::MockPriceFeed do
  subject(:feed) { described_class.new }

  before do
    create(:investing_price_point, priced_on: Date.new(2026, 1, 2), price_cents: 3_000)
    create(:investing_price_point, priced_on: Date.new(2026, 1, 5), price_cents: 3_200)
    create(:investing_price_point, priced_on: Date.new(2026, 1, 9), price_cents: 9_999)
  end

  it "returns the price on the date" do
    expect(feed.current_price_cents("XEQT", as_of: Date.new(2026, 1, 5))).to eq(3_200)
  end

  it "falls back to the latest earlier price, ignoring future ones" do
    expect(feed.current_price_cents("XEQT", as_of: Date.new(2026, 1, 4))).to eq(3_000)
    expect(feed.current_price_cents("XEQT", as_of: Date.new(2026, 1, 8))).to eq(3_200)
  end

  it "defaults to today" do
    travel_to(Time.zone.local(2026, 1, 6, 12)) { expect(feed.current_price_cents("XEQT")).to eq(3_200) }
  end

  it "raises before the first price or for an unknown symbol" do
    expect { feed.current_price_cents("XEQT", as_of: Date.new(2026, 1, 1)) }.to raise_error(Market::MissingPriceError)
    expect { feed.current_price_cents("NOPE") }.to raise_error(Market::MissingPriceError)
  end
end
