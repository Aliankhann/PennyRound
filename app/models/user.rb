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
  validates :sweep_threshold_cents, inclusion: { in: [ 500 ] }

  # Runs inside the same database transaction as the user insert.
  after_create :create_portfolio!
end
