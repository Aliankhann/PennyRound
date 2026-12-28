class Roundup < ApplicationRecord
  # Named :purchase because `belongs_to :transaction` collides with ActiveRecord#transaction.
  belongs_to :purchase, class_name: "Transaction", foreign_key: :transaction_id, inverse_of: :roundup
  belongs_to :sweep, optional: true

  enum :status, { pending: "pending", invested: "invested", cancelled: "cancelled" }, validate: true

  validates :base_amount_cents, numericality: { only_integer: true, in: 1..99 }
  validates :multiplier, inclusion: { in: User::MULTIPLIERS }
  validates :amount_cents, numericality: { only_integer: true, greater_than: 0 }
  validate :amount_matches_multiplier
  validate :sweep_matches_status

  private
    def amount_matches_multiplier
      return unless base_amount_cents && multiplier && amount_cents
      errors.add(:amount_cents, "must equal base times multiplier") unless amount_cents == base_amount_cents * multiplier
    end

    def sweep_matches_status
      errors.add(:sweep, "must be present only when invested") unless invested? == sweep.present?
    end
end
