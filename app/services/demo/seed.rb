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

    SYMBOL = "XEQT"
    SWEEP_WEEKS = 24
    SWEEP_CENTS = 500
    ACQUISITION_PRICE_CENTS = 3_000
    # The last six days up to the seed date: a mixed trend ending at $32.40.
    TREND_CENTS = [ 3_040, 3_015, 3_110, 3_085, 3_195, 3_240 ].freeze
    # Flat fictional quotes for the other choices in Settings.
    OTHER_PRICES = { "VFV" => 15_000, "XBAL" => 2_800 }.freeze

    # Ten purchases ending in .50 per sweep, so each week rounds up to exactly $5.00.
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

    EXPECTED_INVESTED_CENTS = SWEEP_WEEKS * SWEEP_CENTS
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

      # The Sunday before the price trend starts, so every past sweep was at the flat price.
      def last_sweep_date
        (@anchor - TREND_CENTS.size).beginning_of_week - 1
      end

      def first_sweep_date
        last_sweep_date - 7 * (SWEEP_WEEKS - 1)
      end

      def seed_prices
        days = ((first_sweep_date - 6)..@anchor).to_a
        flat = Array.new(days.size - TREND_CENTS.size, ACQUISITION_PRICE_CENTS)
        series = { SYMBOL => flat + TREND_CENTS }
        OTHER_PRICES.each { |symbol, cents| series[symbol] = Array.new(days.size, cents) }

        series.each do |symbol, prices|
          days.zip(prices) do |day, price_cents|
            PricePoint.find_or_initialize_by(symbol: symbol, priced_on: day).update!(price_cents: price_cents)
          end
        end
      end

      def seed_history(user)
        holding_shares = BigDecimal("0")

        SWEEP_WEEKS.times do |week|
          sunday = first_sweep_date + 7 * week
          roundups = HISTORY_PURCHASES.each_with_index.map do |purchase, index|
            external_id = format("demo-seed:sweep:%02d:purchase:%02d", week + 1, index + 1)
            create_purchase(user, purchase, external_id, at(sunday - 6 + index % 6, 8 + index))
          end

          executed_at = at(sunday, 23)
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

      # Spread across the anchor's week so far, so they belong to the open pool and none is in the future.
      def seed_pending(user)
        week_start = @anchor.beginning_of_week.in_time_zone
        span = [ Time.current, @anchor.in_time_zone.end_of_day ].min - week_start

        PENDING_PURCHASES.each_with_index do |purchase, index|
          time = week_start + span * (index + 1) / (PENDING_PURCHASES.size + 1)
          create_purchase(user, purchase, "demo-seed:pending:#{index + 1}", time)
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

        check("sweep count", sweeps.size, SWEEP_WEEKS)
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
