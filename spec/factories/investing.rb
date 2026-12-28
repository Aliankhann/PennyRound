# Prefixed with investing_ so they cannot collide with the ledger factories.
FactoryBot.define do
  factory :investing_price_point, class: "PricePoint" do
    symbol { "XEQT" }
    price_cents { 3_000 }
    priced_on { Date.current }
  end

  factory :investing_purchase, class: "Transaction" do
    user
    kind { "purchase" }
    merchant { "Test Cafe" }
    category { "coffee" }
    amount_cents { 401 }
    currency { "CAD" }
    occurred_at { Time.current }
    sequence(:external_id) { |n| "investing-#{n}" }
  end

  factory :investing_roundup, class: "Roundup" do
    purchase factory: :investing_purchase
    base_amount_cents { 99 }
    multiplier { 1 }
    amount_cents { base_amount_cents * multiplier }
    status { "pending" }
  end
end
