# PennyRound

A round-up investing **simulator**: purchases are rounded up to the next dollar, the spare change
pools for the week up to a limit you set, and each Sunday night it is "invested" into the ETF you
chose, in fractional shares at a made-up price.

No real money, bank connection, brokerage or market data is involved. Prices are fictional.
PennyRound is not affiliated with any financial company and is not financial advice.

- **Live demo:** TODO (add the Render URL after deploying)
- **CI:** [GitHub Actions](https://github.com/Aliankhann/PennyRound/actions)

![Silent walkthrough: a purchase is rounded up, pooled for the week, invested, then capped by a weekly limit](docs/demo.gif)

## Features

- Email and password accounts
- Simulated purchases with a 1x, 2x or 3x round-up multiplier
- A weekly spending-change limit you set, and a choice of three (fictional-price) ETFs
- Weekly investment of the pool by a background job, or on demand with "Close week now"
- Full refunds
- Portfolio value, gain and history from mock prices

### Simulation limits

- CAD only; made-up prices labelled XEQT, VFV and XBAL
- No fees, dividends, FX, splits, sales or tax rules. Cost basis is a simple sum of amounts invested
- No partial refunds. Refunding after the round-up was invested leaves the investment in place
- No password reset (the app sends no email)

To run it locally see [`docs/LOCAL_DEMO.md`](docs/LOCAL_DEMO.md). The plan for an app and a
financial-institution partnership is in [`docs/ROADMAP.md`](docs/ROADMAP.md).

## Stack

Ruby 3.4, Rails 8.1, PostgreSQL, ERB with Hotwire (Turbo and Stimulus), Tailwind, Chartkick,
Solid Queue, RSpec and FactoryBot, RuboCop (rails-omakase), Brakeman, GitHub Actions, Render.

A single Rails monolith: controllers call plain Ruby service objects (`app/services`), which
write to Postgres. Jobs call the same services. Service signatures are in `docs/CONTRACTS.md`.

```mermaid
erDiagram
  USER ||--o{ SESSION : has
  USER ||--|| PORTFOLIO : has
  USER ||--o{ TRANSACTION : makes
  TRANSACTION ||--o| ROUNDUP : produces
  TRANSACTION ||--o| TRANSACTION : "refunded by"
  SWEEP ||--o{ ROUNDUP : "funded by"
  PORTFOLIO ||--o{ SWEEP : executes
  PORTFOLIO ||--o{ HOLDING : caches
```

`PRICE_POINT` (symbol, date, price) stands alone.

## Money rules

- Money is integer cents. Shares are `BigDecimal` in `decimal(24,12)`, rounded half-up. No floats.
- Round-up is `(100 - cents % 100) % 100`, times the multiplier in force at purchase time. Later
  setting changes never alter past round-ups.
- **Idempotent purchases:** `(user_id, external_id)` is unique. A retry with the same key must not
  create a second purchase; the same key with different data is an error.
- **One lock:** every financial change runs inside `user.with_lock`, so purchase, refund and
  sweep cannot interleave for one user.
- **Sweeps** are append-only records of executed trades. Holdings are a cached total updated in
  the same database transaction, so they can be reconciled against sweeps.
- Invariants are also enforced in the database with CHECK, unique and foreign key constraints.
- Jobs are assumed to run at least once, never exactly once.

Trade-offs and reasons are logged in [`DECISIONS.md`](DECISIONS.md).

## Local setup

Needs Ruby 3.4 (see `.ruby-version`) and a running PostgreSQL.

    bundle install
    bin/rails db:prepare
    bin/rails db:seed
    bin/dev              # web, Tailwind watcher and job worker (bin/jobs)

To run the pieces separately: `bin/rails server`, `bin/rails tailwindcss:watch`, `bin/jobs`.

The seed creates `demo@pennyround.example` with password `pennyround-demo` (development only),
holding 24 past weekly investments ($120.00 invested, worth $129.60) and $4.65 pending. Running it again
changes nothing.

### Environment variables

| Name | Used for | Default |
|---|---|---|
| `DEMO_EMAIL` | Demo account | `demo@pennyround.example` |
| `DEMO_PASSWORD` | Demo account | `pennyround-demo`; **none in production** |
| `SEED_DATE` | Last day of the seeded price history (`YYYY-MM-DD`) | today |
| `DATABASE_URL` | Production database | required in production |
| `RAILS_MASTER_KEY` | Decrypts credentials in production | required in production |
| `SOLID_QUEUE_IN_PUMA` | Run jobs inside the web process | unset |
| `SOLID_QUEUE_SUPERVISOR_MODE` | `async` runs jobs as threads inside Puma | forked processes |
| `DB_POOL` | Production database pool size | 10 |

## Tests and checks

    bin/rails tailwindcss:build
    bundle exec rspec
    bin/rubocop
    bin/brakeman
    bin/bundler-audit
    bin/importmap audit

CI runs these on pull requests and on pushes to `main` and `ak/**`.

## Deployment

See [`docs/DEPLOY.md`](docs/DEPLOY.md).

## Next steps

Password reset by email, partial refunds, real time-weighted returns, per-user time zones and an
isolated guest demo.

## How this was built

I started from a written build specification. The code was implemented with AI agent assistance
(Claude, working in parallel on separate parts). `DECISIONS.md` records which choices came from the
spec, which the agent made and which the owner made.

TODO (owner): describe in your own words what you reviewed, changed and learned.
