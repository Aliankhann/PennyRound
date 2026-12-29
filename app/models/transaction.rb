class Transaction < ApplicationRecord
  CATEGORIES = %w[coffee groceries dining transit shopping entertainment other].freeze
  MAX_PURCHASE_CENTS = 1_000_000 # $10,000.00

  belongs_to :user
  belongs_to :original_transaction, class_name: "Transaction", optional: true
  has_one :refund, class_name: "Transaction", foreign_key: :original_transaction_id,
    inverse_of: :original_transaction, dependent: :restrict_with_exception
  has_one :roundup, inverse_of: :purchase, dependent: :restrict_with_exception

  enum :kind, { purchase: "purchase", refund: "refund" }, validate: true, instance_methods: false, scopes: false

  validates :merchant, presence: true, length: { maximum: 100 }
  validates :category, inclusion: { in: CATEGORIES }
  validates :currency, inclusion: { in: [ "CAD" ] }
  validates :external_id, presence: true, length: { maximum: 100 }, uniqueness: { scope: :user_id }
  validates :occurred_at, presence: true
  validates :amount_cents, numericality: { only_integer: true, other_than: 0 }

  scope :recent, -> { order(occurred_at: :desc, id: :desc) }

  def purchase? = kind == "purchase"
  def refund? = kind == "refund"
  def refunded? = refund.present?
  def refundable? = purchase? && !refunded?
end
