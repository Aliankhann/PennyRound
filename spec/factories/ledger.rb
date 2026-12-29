FactoryBot.define do
  factory :transaction do
    user
    merchant { "Coffee shop" }
    amount_cents { 435 }
    category { "coffee" }
    kind { "purchase" }
    occurred_at { Time.current }
    external_id { SecureRandom.uuid }

    trait :refund do
      kind { "refund" }
      original_transaction { association :transaction, user: user }
      amount_cents { -original_transaction.amount_cents }
    end
  end

  factory :roundup do
    purchase { association :transaction }
    base_amount_cents { 65 }
    multiplier { 1 }
    amount_cents { base_amount_cents * multiplier }
    status { "pending" }
  end
end
