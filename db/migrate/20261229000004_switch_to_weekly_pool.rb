class SwitchToWeeklyPool < ActiveRecord::Migration[8.1]
  def change
    remove_check_constraint :users, "sweep_threshold_cents = 500", name: "users_threshold_fixed"
    remove_column :users, :sweep_threshold_cents, :integer, null: false, default: 500

    add_column :users, :weekly_cap_cents, :integer, null: false, default: 2000
    add_column :users, :etf_symbol, :string, null: false, default: "XEQT"
    add_check_constraint :users, "weekly_cap_cents BETWEEN 100 AND 10000", name: "users_weekly_cap_range"
    add_check_constraint :users, "etf_symbol IN ('XEQT', 'VFV', 'XBAL')", name: "users_etf_allowed"

    # The weekly cap can trim the last round-up, so the amount may be below base x multiplier.
    remove_check_constraint :roundups, "amount_cents = base_amount_cents * multiplier", name: "roundups_amount_product"
    add_check_constraint :roundups, "amount_cents > 0 AND amount_cents <= base_amount_cents * multiplier",
      name: "roundups_amount_within_product"
  end
end
