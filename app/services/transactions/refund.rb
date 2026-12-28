module Transactions
  # Full refund of a purchase. A pending round-up is cancelled; an invested one stays invested.
  class Refund
    Result = Data.define(:transaction, :already_invested) do
      def already_invested? = already_invested
    end

    def self.call(user:, transaction_id:, external_id:)
      new(user:, transaction_id:, external_id:).call
    end

    def initialize(user:, transaction_id:, external_id:)
      @user = user
      @transaction_id = transaction_id
      @external_id = external_id.to_s.scrub.delete("\u0000").strip
    end

    def call
      raise ValidationError, "External ID can't be blank" if @external_id.empty?
      raise ValidationError, "External ID is too long" if @external_id.length > Record::MAX_TEXT_LENGTH

      @user.with_lock do
        # Scoped to the user: someone else's id raises RecordNotFound, same as a missing one.
        original = @user.transactions.find(@transaction_id)
        refund = find_replay(original) || create_refund(original)

        Result.new(transaction: refund, already_invested: original.roundup&.invested? || false)
      end
    end

    private
      def find_replay(original)
        existing = @user.transactions.find_by(external_id: @external_id)
        return unless existing

        unless existing.refund? && existing.original_transaction_id == original.id
          raise IdempotencyConflict, "external_id was already used for a different transaction"
        end

        existing
      end

      def create_refund(original)
        raise NotRefundable, "Only purchases can be refunded" unless original.purchase?
        raise NotRefundable, "This purchase has already been refunded" if original.refunded?

        refund = @user.transactions.create!(
          kind: :refund, original_transaction: original, merchant: original.merchant,
          category: original.category, amount_cents: -original.amount_cents,
          external_id: @external_id, occurred_at: Time.current
        )
        original.roundup.cancelled! if original.roundup&.pending?
        refund
      end
  end
end
