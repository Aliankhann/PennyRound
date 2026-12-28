# The only place cents become display strings. Integer math, no floats.
module MoneyHelper
  def money(cents, signed: false)
    dollars, rest = cents.abs.divmod(100)
    sign = if cents.negative? then "−" elsif signed && cents.positive? then "+" else "" end
    "#{sign}$#{number_with_delimiter(dollars)}.#{rest.to_s.rjust(2, '0')}"
  end
end
