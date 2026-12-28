class SettingsController < ApplicationController
  EXAMPLE_PURCHASE_CENTS = 435

  def show
    prepare
  end

  def update
    raw = params.expect(user: [ :roundup_multiplier ])[:roundup_multiplier].to_s

    # Compare the raw string: the integer column would silently turn "2.5" into 2.
    if User::MULTIPLIERS.map(&:to_s).include?(raw)
      # Same lock as purchases, so a purchase sees either the old or the new multiplier.
      Current.user.with_lock { Current.user.update!(roundup_multiplier: raw.to_i) }
      redirect_to settings_path, status: :see_other, notice: "Saved. #{raw}x applies to future purchases."
    else
      flash.now[:alert] = "Choose a multiplier of 1x, 2x or 3x."
      prepare
      render :show, status: :unprocessable_content
    end
  end

  private
    def prepare
      @multiplier = Current.user.roundup_multiplier
      @threshold_cents = Current.user.sweep_threshold_cents
    end
end
