require "rails_helper"

RSpec.describe Roundups::Calculator do
  # amount => [1x, 2x, 3x], from the spec table.
  {
    435 => [ 65, 130, 195 ],
    899 => [ 1, 2, 3 ],
    1500 => [ 0, 0, 0 ],
    1 => [ 99, 198, 297 ],
    50 => [ 50, 100, 150 ],
    0 => [ 0, 0, 0 ],
    -435 => [ 0, 0, 0 ]
  }.each do |amount_cents, expected|
    it "rounds up #{amount_cents} cents to #{expected.join(' / ')} at 1x / 2x / 3x" do
      results = [ 1, 2, 3 ].map { |m| described_class.call(amount_cents: amount_cents, multiplier: m) }

      expect(results).to eq(expected)
    end
  end

  it "defaults to 1x" do
    expect(described_class.call(amount_cents: 435)).to eq(65)
  end

  [ 4.35, "435", nil, BigDecimal("435") ].each do |bad|
    it "rejects amount_cents #{bad.inspect}" do
      expect { described_class.call(amount_cents: bad) }.to raise_error(ArgumentError)
    end
  end

  [ 0, 4, -1, 2.0, "2", nil ].each do |bad|
    it "rejects multiplier #{bad.inspect}" do
      expect { described_class.call(amount_cents: 435, multiplier: bad) }.to raise_error(ArgumentError)
    end
  end
end
