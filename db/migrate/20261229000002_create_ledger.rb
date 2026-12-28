class CreateLedger < ActiveRecord::Migration[8.1]
  def change
    create_table :transactions do |t|
      t.references :user, null: false, foreign_key: true, index: false
      t.string :merchant, null: false
      t.bigint :amount_cents, null: false
      t.string :currency, null: false, default: "CAD"
      t.string :category, null: false
      t.string :kind, null: false
      t.datetime :occurred_at, null: false
      t.string :external_id, null: false
      t.references :original_transaction, foreign_key: { to_table: :transactions }, index: { unique: true }
      t.timestamps

      t.index [ :user_id, :external_id ], unique: true
      t.index [ :user_id, :occurred_at ]
      t.check_constraint "currency = 'CAD'", name: "transactions_currency_cad"
      t.check_constraint "(kind = 'purchase' AND amount_cents > 0 AND original_transaction_id IS NULL) OR " \
        "(kind = 'refund' AND amount_cents < 0 AND original_transaction_id IS NOT NULL)",
        name: "transactions_kind_sign_reference"
    end

    create_table :portfolios do |t|
      t.references :user, null: false, foreign_key: true, index: { unique: true }
      t.string :name, null: false, default: "Round-up Portfolio"
      t.string :currency, null: false, default: "CAD"
      t.timestamps
      t.check_constraint "currency = 'CAD'", name: "portfolios_currency_cad"
    end

    create_table :sweeps do |t|
      t.references :portfolio, null: false, foreign_key: true
      t.string :symbol, null: false, default: "XEQT"
      t.bigint :amount_cents, null: false
      t.bigint :price_cents, null: false
      t.decimal :shares, precision: 24, scale: 12, null: false
      t.datetime :executed_at, null: false
      t.timestamps
      t.check_constraint "amount_cents > 0 AND price_cents > 0 AND shares > 0", name: "sweeps_positive"
    end

    create_table :roundups do |t|
      t.references :transaction, null: false, foreign_key: true, index: { unique: true }
      t.references :sweep, foreign_key: true
      t.integer :base_amount_cents, null: false
      t.integer :multiplier, null: false
      t.integer :amount_cents, null: false
      t.string :status, null: false, default: "pending"
      t.timestamps
      t.check_constraint "base_amount_cents BETWEEN 1 AND 99", name: "roundups_base_range"
      t.check_constraint "multiplier IN (1, 2, 3)", name: "roundups_multiplier_allowed"
      t.check_constraint "amount_cents = base_amount_cents * multiplier", name: "roundups_amount_product"
      t.check_constraint "status IN ('pending', 'invested', 'cancelled')", name: "roundups_status_allowed"
      t.check_constraint "(status = 'invested') = (sweep_id IS NOT NULL)", name: "roundups_sweep_iff_invested"
    end

    create_table :holdings do |t|
      t.references :portfolio, null: false, foreign_key: true, index: false
      t.string :symbol, null: false
      t.decimal :shares, precision: 24, scale: 12, null: false, default: 0
      t.bigint :cost_basis_cents, null: false, default: 0
      t.timestamps
      t.index [ :portfolio_id, :symbol ], unique: true
      t.check_constraint "shares >= 0 AND cost_basis_cents >= 0", name: "holdings_non_negative"
    end

    create_table :price_points do |t|
      t.string :symbol, null: false
      t.bigint :price_cents, null: false
      t.date :priced_on, null: false
      t.timestamps
      t.index [ :symbol, :priced_on ], unique: true
      t.check_constraint "price_cents > 0", name: "price_points_positive"
    end
  end
end
