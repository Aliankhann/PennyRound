module Roundups
  # Spare change in cents to the next dollar, times the multiplier.
  class Calculator
    def self.call(amount_cents:, multiplier: 1)
      raise ArgumentError, "amount_cents must be an Integer" unless amount_cents.is_a?(Integer)
      # The class check matters: [1, 2, 3].include?(2.0) is true and would return a Float.
      unless multiplier.is_a?(Integer) && User::MULTIPLIERS.include?(multiplier)
        raise ArgumentError, "multiplier must be 1, 2 or 3"
      end
      return 0 if amount_cents <= 0

      ((100 - amount_cents % 100) % 100) * multiplier
    end
  end
end
