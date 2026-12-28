# Safe to run repeatedly (every deploy runs it). See app/services/demo/seed.rb.
# Env: DEMO_EMAIL, DEMO_PASSWORD (required in production to create the demo account),
# SEED_DATE (YYYY-MM-DD, defaults to today).
result = Demo::Seed.call

case result.status
when :created then puts "Seeds: created demo account #{result.user.email_address}."
when :existing then puts "Seeds: demo account already seeded, nothing changed."
when :skipped
  puts(result.user ? "Seeds: demo email belongs to an account this seed did not create; left untouched." :
                     "Seeds: DEMO_PASSWORD not set; no demo account created (price data is present).")
end
