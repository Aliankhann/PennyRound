module Transactions
  # Invalid user input. `errors` is an array of human-readable messages.
  class ValidationError < StandardError
    attr_reader :errors

    def initialize(errors)
      @errors = Array(errors)
      super(@errors.to_sentence)
    end
  end

  # Same external_id reused with a different payload.
  class IdempotencyConflict < StandardError; end

  class NotRefundable < StandardError; end
end
