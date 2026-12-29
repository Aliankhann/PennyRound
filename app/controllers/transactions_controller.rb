class TransactionsController < ApplicationController
  include WeeklyPool

  PER_PAGE = 25
  MAX_PAGE = 100_000

  def index
    load_feed
  end

  def new
    prepare_form
  end

  def create
    attributes = purchase_params
    purchase = Transactions::Record.call(
      user: Current.user, merchant: attributes[:merchant], amount: attributes[:amount],
      category: attributes[:category], external_id: attributes[:external_id]
    )
    redirect_to root_path, status: :see_other, notice: recorded_notice(purchase)
  rescue Transactions::ValidationError => e
    render_form(attributes, e.errors)
  rescue Transactions::IdempotencyConflict
    render_form(attributes, [ "That form was already used for a different purchase. Check your activity, then submit again." ])
  end

  def refund
    result = Transactions::Refund.call(user: Current.user, transaction_id: params[:id], external_id: params[:external_id])
    notice = "Refund recorded."
    notice += " The round-up was already invested, so that investment stays in your portfolio." if result.already_invested?
    redirect_to transactions_path, status: :see_other, notice: notice
  rescue Transactions::ValidationError, Transactions::NotRefundable, Transactions::IdempotencyConflict => e
    flash.now[:alert] = e.message
    load_feed
    render :index, status: :unprocessable_content
  end

  private
    def purchase_params
      params.expect(transaction: [ :merchant, :amount, :category, :external_id ])
    end

    def prepare_form(attributes = {})
      @form = attributes.to_h.symbolize_keys
      # A new key for every rendered form; a double submit of one form reuses it.
      @external_id = SecureRandom.uuid
      @multiplier = Current.user.roundup_multiplier
    end

    def render_form(attributes, errors)
      @errors = errors
      prepare_form(attributes)
      render :new, status: :unprocessable_content
    end

    def load_feed
      load_weekly_pool
      @page = params[:page].to_i.clamp(1, MAX_PAGE)
      records = Current.user.transactions.recent.includes(:roundup, :refund)
        .offset((@page - 1) * PER_PAGE).limit(PER_PAGE + 1).to_a
      @next_page = @page + 1 if records.size > PER_PAGE
      @transactions = records.first(PER_PAGE)
    end

    def recorded_notice(purchase)
      roundup = purchase.roundup
      if roundup.nil?
        return "Purchase added. It was a whole dollar, so there is no round-up." if (purchase.amount_cents % 100).zero?

        return "Purchase added. You have reached this week's round-up limit."
      end

      notice = "Purchase added with a #{helpers.money(roundup.amount_cents)} round-up."
      notice += " Trimmed to fit your weekly limit." if roundup.amount_cents < roundup.base_amount_cents * roundup.multiplier
      notice
    end
end
