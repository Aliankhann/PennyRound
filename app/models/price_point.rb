class PricePoint < ApplicationRecord
  validates :symbol, :priced_on, presence: true
  validates :priced_on, uniqueness: { scope: :symbol }
  validates :price_cents, numericality: { only_integer: true, greater_than: 0 }
end
