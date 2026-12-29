class Holding < ApplicationRecord
  belongs_to :portfolio

  validates :symbol, presence: true, uniqueness: { scope: :portfolio_id }
  validates :shares, numericality: { greater_than_or_equal_to: 0 }
  validates :cost_basis_cents, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
end
