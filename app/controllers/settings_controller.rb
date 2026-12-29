class SettingsController < ApplicationController
  EXAMPLE_PURCHASE_CENTS = 435

  def show
    prepare
  end

  def update
    changes = settings_changes

    # The lock reloads the user, so assign inside it.
    saved = changes && Current.user.with_lock { Current.user.update(changes) }

    if saved
      redirect_to settings_path, status: :see_other, notice: "Saved. Changes apply to future purchases."
    else
      Current.user.restore_attributes
      flash.now[:alert] = "Choose 1x, 2x or 3x, a weekly limit from $1 to $100, and a listed ETF."
      prepare
      render :show, status: :unprocessable_content
    end
  end

  private
    # nil when anything submitted is not a plain allowed value.
    def settings_changes
      raw = params.expect(user: [ :roundup_multiplier, :weekly_cap_dollars, :etf_symbol ])
      changes = {}

      if raw.key?(:roundup_multiplier)
        return unless User::MULTIPLIERS.map(&:to_s).include?(raw[:roundup_multiplier].to_s)

        changes[:roundup_multiplier] = raw[:roundup_multiplier].to_i
      end
      if raw.key?(:weekly_cap_dollars)
        return unless raw[:weekly_cap_dollars].to_s.match?(/\A\d{1,3}\z/)

        changes[:weekly_cap_cents] = raw[:weekly_cap_dollars].to_i * 100
      end
      changes[:etf_symbol] = raw[:etf_symbol].to_s if raw.key?(:etf_symbol)
      changes
    end

    def prepare
      @multiplier = Current.user.roundup_multiplier
      @cap_dollars = Current.user.weekly_cap_cents / 100
      @etf_symbol = Current.user.etf_symbol
    end
end
