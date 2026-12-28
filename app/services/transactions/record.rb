module Transactions
  # Records a simulated purchase and its pending round-up. Safe to retry with the same external_id.
  class Record
    # Plain non-negative decimal with at most two places: no sign, exponent, separators, NaN or Infinity.
    AMOUNT_FORMAT = /\A(?:\d+(?:\.\d{1,2})?|\.\d{1,2})\z/
    MAX_AMOUNT_LENGTH = 20
    MAX_TEXT_LENGTH = 100

    def self.call(user:, merchant:, amount:, category:, external_id:)
      new(user:, merchant:, amount:, category:, external_id:).call
    end

    def initialize(user:, merchant:, amount:, category:, external_id:)
      @user = user
      @merchant = clean(merchant)
      @amount = amount
      @category = clean(category)
      @external_id = clean(external_id)
    end

    def call
      amount_cents = validate!

      purchase, sweep_due = @user.with_lock do
        record = find_replay(amount_cents) || create_purchase(amount_cents)
        [ record, @user.roundups.pending.sum(:amount_cents) >= @user.sweep_threshold_cents ]
      end

      # Also runs on replays: the job is idempotent, and a retry can recover a lost enqueue.
      # enqueue_after_transaction_commit on the job covers callers that wrap us in a transaction.
      ProcessSweepJob.perform_later(@user.id) if sweep_due
      purchase
    end

    private
      def clean(value)
        value.to_s.scrub.delete("\u0000").strip
      end

      def validate!
        errors = []
        errors << "Merchant can't be blank" if @merchant.empty?
        errors << "Merchant is too long (maximum is #{MAX_TEXT_LENGTH} characters)" if @merchant.length > MAX_TEXT_LENGTH
        errors << "Category is not included in the list" unless Transaction::CATEGORIES.include?(@category)
        errors << "External ID can't be blank" if @external_id.empty?
        errors << "External ID is too long" if @external_id.length > MAX_TEXT_LENGTH
        amount_cents = parse_amount(errors)
        raise ValidationError, errors if errors.any?

        amount_cents
      end

      def parse_amount(errors)
        raw = @amount.is_a?(String) ? @amount.scrub.strip : ""
        unless raw.length <= MAX_AMOUNT_LENGTH && AMOUNT_FORMAT.match?(raw)
          errors << "Amount must be a positive number with at most two decimal places"
          return
        end

        cents = (BigDecimal(raw) * 100).to_i
        errors << "Amount must be greater than zero" if cents.zero?
        errors << "Amount is over the purchase limit" if cents > Transaction::MAX_PURCHASE_CENTS
        cents
      end

      def find_replay(amount_cents)
        existing = @user.transactions.find_by(external_id: @external_id)
        return unless existing

        same = existing.purchase? && existing.merchant == @merchant &&
          existing.amount_cents == amount_cents && existing.category == @category
        raise IdempotencyConflict, "external_id was already used for a different transaction" unless same

        existing
      end

      def create_purchase(amount_cents)
        purchase = @user.transactions.create!(
          kind: :purchase, merchant: @merchant, amount_cents: amount_cents, category: @category,
          external_id: @external_id, occurred_at: Time.current
        )
        create_roundup(purchase)
        purchase
      end

      def create_roundup(purchase)
        base = Roundups::Calculator.call(amount_cents: purchase.amount_cents)
        return if base.zero?

        # with_lock reloaded the user, so this is the multiplier in force right now.
        multiplier = @user.roundup_multiplier
        purchase.create_roundup!(
          base_amount_cents: base, multiplier: multiplier,
          amount_cents: Roundups::Calculator.call(amount_cents: purchase.amount_cents, multiplier: multiplier)
        )
      end
  end
end
