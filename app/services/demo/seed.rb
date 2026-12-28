module Demo
  # Controlled seed helper for the reviewer demo (spec page 11).
  #
  # History is written with the models directly, not with Transactions::Record or
  # Sweeps::Process: those stamp the current time and enqueue jobs, and history needs
  # fixed past timestamps. The same ledger rules are applied and then reconciled.
  #
  # Idempotent: once the demo account is seeded, later runs change nothing, so a
  # redeploy never duplicates data or wipes purchases made during a demo.
  class Seed
    class ReconciliationError < StandardError; end

    Result = Data.define(:status, :user) # status: :created, :existing, :skipped

    DEFAULT_EMAIL = "demo@pennyround.example"
    DEVELOPMENT_PASSWORD = "pennyround-demo"

    SYMBOL = Sweep::SYMBOL
    SWEEP_DAYS = 24
    SWEEP_CENTS = 500
    ACQUISITION_PRICE_CENTS = 3_000
    # The last six days up to the seed date: a mixed trend ending at $32.40.
    TREND_CENTS = [ 3_040, 3_015, 3_110, 3_085, 3_195, 3_240 ].freeze

    # Ten purchases ending in .50 per sweep, so each day rounds up to exactly $5.00.
    HISTORY_PURCHASES = [
      [ "Maple Leaf Coffee", "coffee", 450 ],
      [ "Northside Grocer", "groceries", 3_650 ],
      [ "Harbour Transit", "transit", 350 ],
      [ "Juniper Lunch Counter", "dining", 1_250 ],
      [ "Paper Lantern Books", "shopping", 1_850 ],
      [ "Blue Door Bakery", "coffee", 650 ],
      [ "Cedar Street Market", "groceries", 2_250 ],
      [ "Lakeview Cinema", "entertainment", 1_450 ],
      [ "Copper Kettle Diner", "dining", 1_750 ],
      [ "Fern & Co. Hardware", "other", 950 ]
    ].freeze

    # Four 99-cent round-ups and one 69-cent: $4.65 pending.
    PENDING_PURCHASES = [
      [ "Northside Grocer", "groceries", 3_601 ],
      [ "Harbour Transit", "transit", 401 ],
      [ "Juniper Lunch Counter", "dining", 1_401 ],
      [ "Paper Lantern Books", "shopping", 2_201 ],
      [ "Blue Door Bakery", "coffee", 531 ]
    ].freeze

    EXPECTED_INVESTED_CENTS = SWEEP_DAYS * SWEEP_CENTS
    EXPECTED_PENDING_CENTS = 465
    EXPECTED_VALUE_CENTS = 12_960
    MARKER_EXTERNAL_ID = "demo-seed:pending:1"

    def self.call(...) = new(...).call

    # anchor_date is the last day of the price series ("today" of the demo).
    # With a nil password the demo account is not created (production default).
    def initialize(email: default_email, password: default_password, anchor_date: default_anchor_date)
      @email = email
      @password = password
      @anchor = anchor_date
      raise ArgumentError, "anchor_date cannot be in the future" if @anchor > Date.current
    end

    def call
      ApplicationRecord.transaction do
        existing = User.find_by(email_address: @email)
        if existing
          # An account that was not created by this seed is never written to.
          seeded = existing.transactions.exists?(external_id: MARKER_EXTERNAL_ID)
          next Result.new(status: seeded ? :existing : :skipped, user: existing)
        end

        if @password.blank?
          # Registered users still need a quote to sweep against.
          seed_prices unless PricePoint.exists?(symbol: SYMBOL)
          next Result.new(status: :skipped, user: nil)
        end

        seed_prices
        user = User.create!(email_address: @email, password: @password)
        seed_history(user)
        seed_pending(user)
        reconcile!(user)
        Result.new(status: :created, user: user)
      end
    end

    private
      def default_email
        ENV["DEMO_EMAIL"].presence || DEFAULT_EMAIL
      end

      def default_password
        ENV["DEMO_PASSWORD"].presence || (DEVELOPMENT_PASSWORD unless Rails.env.production?)
      end

      def default_anchor_date
        ENV["SEED_DATE"].present? ? Date.iso8601(ENV["SEED_DATE"]) : Date.current
      end

      def first_sweep_date
        @anchor - (TREND_CENTS.size + SWEEP_DAYS - 1)
      end

      def seed_prices
        prices = Array.new(SWEEP_DAYS, ACQUISITION_PRICE_CENTS) + TREND_CENTS
        prices.each_with_index do |price_cents, offset|
          point = PricePoint.find_or_initialize_by(symbol: SYMBOL, priced_on: first_sweep_date + offset)
          point.update!(price_cents: price_cents)
        end
      end

      def seed_history(user)
        holding_shares = BigDecimal("0")

        SWEEP_DAYS.times do |day|
          date = first_sweep_date + day
          roundups = HISTORY_PURCHASES.each_with_index.map do |purchase, index|
            external_id = format("demo-seed:sweep:%02d:purchase:%02d", day + 1, index + 1)
            create_purchase(user, purchase, external_id, at(date, 8 + index))
          end

          executed_at = at(date, 18)
          shares = (BigDecimal(SWEEP_CENTS) / ACQUISITION_PRICE_CENTS).round(12, BigDecimal::ROUND_HALF_UP)
          sweep = user.portfolio.sweeps.create!(
            symbol: SYMBOL, amount_cents: SWEEP_CENTS, price_cents: ACQUISITION_PRICE_CENTS,
            shares: shares, executed_at: executed_at, created_at: executed_at, updated_at: executed_at
          )
          roundups.each { |roundup| roundup.update!(sweep: sweep, status: :invested, updated_at: executed_at) }
          holding_shares += shares
        end

        user.portfolio.holdings.create!(symbol: SYMBOL, shares: holding_shares, cost_basis_cents: EXPECTED_INVESTED_CENTS)
      end

      # One per day on the five days before the seed date, so none is in the future.
      def seed_pending(user)
        PENDING_PURCHASES.each_with_index do |purchase, index|
          date = @anchor - (PENDING_PURCHASES.size - index)
          create_purchase(user, purchase, "demo-seed:pending:#{index + 1}", at(date, 19))
        end
      end

      def create_purchase(user, (merchant, category, amount_cents), external_id, time)
        transaction = user.transactions.create!(
          kind: "purchase", merchant: merchant, category: category, amount_cents: amount_cents,
          currency: "CAD", external_id: external_id, occurred_at: time, created_at: time, updated_at: time
        )
        base = (100 - amount_cents % 100) % 100
        transaction.create_roundup!(
          base_amount_cents: base, multiplier: 1, amount_cents: base,
          status: :pending, created_at: time, updated_at: time
        )
      end

      def at(date, hour)
        Time.zone.local(date.year, date.month, date.day, hour)
      end

      def reconcile!(user)
        sweeps = user.portfolio.sweeps.includes(:roundups).to_a
        holding = user.portfolio.holdings.find_by!(symbol: SYMBOL)
        price = PricePoint.where(symbol: SYMBOL, priced_on: ..Date.current).order(:priced_on).last.price_cents

        check("sweep count", sweeps.size, SWEEP_DAYS)
        sweeps.each { |sweep| check("round-ups of sweep #{sweep.id}", sweep.roundups.sum(&:amount_cents), sweep.amount_cents) }
        check("total invested", sweeps.sum(&:amount_cents), EXPECTED_INVESTED_CENTS)
        check("holding cost basis", holding.cost_basis_cents, EXPECTED_INVESTED_CENTS)
        check("holding shares", holding.shares, sweeps.sum(&:shares))
        check("pending round-ups", user.roundups.pending.sum(:amount_cents), EXPECTED_PENDING_CENTS)
        check("market value", (holding.shares * price).round(0, BigDecimal::ROUND_HALF_UP).to_i, EXPECTED_VALUE_CENTS)
      end

      def check(label, actual, expected)
        return if actual == expected

        raise ReconciliationError, "Demo seed does not reconcile: #{label} is #{actual}, expected #{expected}"
      end
  end
end
