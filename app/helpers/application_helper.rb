module ApplicationHelper
  CHART_COLORS = [ "#6f6250", "#1f7a55" ].freeze
  PROJECTION_COLORS = [ "#6f6250", "#1f7a55", "#c9a24d", "#3d6f9e" ].freeze

  def nav_link(label, path)
    current = current_page?(path)
    link_to label, path, class: [ "nav-link", ("nav-link-active" if current) ], aria: { current: ("page" if current) }
  end

  # Fixed-point display of a BigDecimal, without going through a Float.
  def decimal(value, places)
    whole, fraction = value.round(places, BigDecimal::ROUND_HALF_UP).to_s("F").split(".")
    "#{whole}.#{fraction.to_s.ljust(places, '0')}"
  end

  def signed_percent(value)
    return "N/A" unless value

    sign = value.round(2).positive? ? "+" : (value.round(2).negative? ? "−" : "")
    "#{sign}#{decimal(value.abs, 2)}%"
  end

  def money_or_dash(cents, signed: false)
    cents ? money(cents, signed: signed) : "—"
  end

  def gain_class(cents)
    return "" if cents.nil? || cents.zero?

    cents.positive? ? "text-leaf-dark" : "text-loss"
  end

  # Chartkick series. Values are exact decimal strings in dollars.
  # Invested comes first so its dashed line is drawn over the value line where they overlap.
  def history_series(points)
    [
      [ "Amount invested", :contributed_cents, { borderDash: [ 6, 4 ] } ],
      [ "Portfolio value", :value_cents, {} ]
    ].map do |name, field, dataset|
      data = points.to_h { |point| [ point.date.iso8601, "%d.%02d" % point.public_send(field).divmod(100) ] }
      { name: name, data: data, dataset: dataset }
    end
  end

  def projection_series(middle, lower, higher, percent)
    [
      [ "You put in", middle, :contributed_cents, { borderDash: [ 6, 4 ] } ],
      [ "At #{percent}% a year", middle, :value_cents, { borderWidth: 4 } ],
      [ "At #{percent - 3}%", lower, :value_cents, {} ],
      [ "At #{percent + 3}%", higher, :value_cents, {} ]
    ].map do |name, points, field, dataset|
      data = points.to_h { |point| [ "Year #{point.year}", "%d.%02d" % point.public_send(field).divmod(100) ] }
      { name: name, data: data, dataset: dataset }
    end
  end

  # [label, css modifier] for a feed row. Needs :roundup and :refund preloaded.
  def transaction_status(transaction)
    return [ "Refunded", "badge-muted" ] if transaction.refund?

    case transaction.roundup&.status
    when "pending" then [ "Pending", "badge-pending" ]
    when "invested" then [ transaction.refunded? ? "Invested, then refunded" : "Invested", "badge-invested" ]
    when "cancelled" then [ "Cancelled by refund", "badge-muted" ]
    else
      return [ "Refunded", "badge-muted" ] if transaction.refunded?

      [ (transaction.amount_cents % 100).zero? ? "No round-up" : "Weekly limit reached", "badge-muted" ]
    end
  end
end
