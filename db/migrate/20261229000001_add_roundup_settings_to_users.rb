class AddRoundupSettingsToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :roundup_multiplier, :integer, null: false, default: 1
    add_column :users, :sweep_threshold_cents, :integer, null: false, default: 500
    add_check_constraint :users, "roundup_multiplier IN (1, 2, 3)", name: "users_multiplier_allowed"
    add_check_constraint :users, "sweep_threshold_cents = 500", name: "users_threshold_fixed"
  end
end
