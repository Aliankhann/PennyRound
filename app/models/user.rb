class User < ApplicationRecord
  MULTIPLIERS = [ 1, 2, 3 ].freeze

  has_secure_password
  has_many :sessions, dependent: :destroy
  # Financial history is never cascade-deleted.
  has_many :transactions, dependent: :restrict_with_exception
  has_many :roundups, through: :transactions
  has_one :portfolio, dependent: :restrict_with_exception

  normalizes :email_address, with: ->(e) { e.strip.downcase }

  validates :email_address, presence: true, uniqueness: true, format: { with: URI::MailTo::EMAIL_REGEXP }
  validates :password, length: { minimum: 8 }, allow_nil: true
  validates :roundup_multiplier, inclusion: { in: MULTIPLIERS }
  validates :weekly_cap_cents, numericality: { only_integer: true, in: 100..10_000 }
  validates :etf_symbol, inclusion: { in: Sweep::ETFS.keys }

  # Round-ups counted against the current week's cap (Monday to Sunday, app time zone).
  # Cancelled (refunded before investing) round-ups give their room back.
  def round_up_cents_this_week
    roundups.where.not(status: :cancelled).where(transactions: { occurred_at: Time.current.all_week }).sum(:amount_cents)
  end

  # Runs inside the same database transaction as the user insert.
  after_create :create_portfolio!
end
