class Sweep < ApplicationRecord
  SYMBOL = "XEQT"

  belongs_to :portfolio
  has_many :roundups, dependent: :restrict_with_exception

  validates :symbol, presence: true
  validates :amount_cents, :price_cents, numericality: { only_integer: true, greater_than: 0 }
  validates :shares, numericality: { greater_than: 0 }
  validates :executed_at, presence: true

  scope :chronological, -> { order(executed_at: :asc, id: :asc) }

  # A sweep is an executed trade: append-only.
  def readonly? = persisted?
end
