# PennyRound: design decisions

The main choices, what each one cost, and the problems hit along the way.
**Who decided:** "Spec" is the written build specification, "Agent" is the AI coding agent that
implemented it, and "Me" is my own call.

## Decisions

| # | Decision | Who | Why | What we gave up |
|---|----------|-----|-----|-----------------|
| 1 | Rails monolith, ERB + Hotwire, no React or separate API | Spec | One deployable, server is the source of truth for money | Richer client interactivity |
| 2 | Integer cents; BigDecimal shares, decimal(24,12) | Spec | Floats cannot represent 0.10 exactly | Must format and convert explicitly |
| 3 | One per-user row lock (`user.with_lock`) for every financial mutation | Spec | One lock, one order, so purchase, refund and sweep cannot interleave | A single user's writes are serialized |
| 4 | Sweeps are append-only truth; holdings are a cached aggregate | Spec | Can always reconcile the holding from sweeps | Two places to keep in step (same DB transaction) |
| 5 | Invariants in the database (CHECK, unique, FK) as well as model validations | Spec | Validations can be skipped or raced; constraints cannot | Rules written twice |
| 6 | `Roundup#purchase` instead of `belongs_to :transaction` | Agent | See Issue 1 | Name differs from the column |
| 7 | One Postgres database, Solid Queue tables included; dropped Solid Cache/Cable | Agent | Rails 8.1 defaults to four production databases; one is cheaper and simpler to host | Queue load shares the app database; enqueue is still not atomic with our commit (separate step), so a reconciler job is kept |
| 8 | Purchase limit $10,000 | Agent | Spec says reject "over-limit" but gives no number | Arbitrary |
| 9 | Portfolio created by `User after_create` | Agent | Same DB transaction as signup, and every path (seeds, tests, signup) gets one | Callbacks are less explicit than a service |
| 10 | App time zone is Eastern | Agent | The spec schedules in Eastern time; price dates use `Date.current` | No per-user time zones |
| 11 | Removed password reset, Kamal, Active Storage, jbuilder | Agent | No mail delivery, deploying to Render, unused | Users cannot reset a password |
| 12 | Amounts accepted only as a plain decimal string (max two places), parsed with BigDecimal | Agent | Rejects `1e5`, `NaN`, signs, commas and Floats before they become money | `$1,000` with a comma is rejected |
| 13 | A replayed request (same `external_id`) returns the original | Agent | Retries are safe | Nothing |
| 14 | Weekly close job runs hourly, not once on Monday | Agent | A missed run is picked up by the next; the sweep re-checks under the lock | Most runs find nothing |
| 15 | Valuation reads holdings; history is rebuilt from sweeps, loading each ETF's prices once | Agent | Each past date only sees what existed then | All price rows are loaded into memory |
| 16 | Deploy on Render: one web service + one Postgres, Solid Queue inside Puma | Spec + Agent | Cheapest setup that still runs jobs | Web and jobs share one process and fail together |
| 17 | Solid Queue in `async` (threaded) mode in production | Agent | Measured about 115-130 MB vs about 240-250 MB PSS forked; the free instance has 512 MB | Less isolation than the recommended fork mode |
| 18 | Migrations and seeding run in the build script | Agent | Render free has no pre-deploy command or shell | A build can change the database before the new code is live |
| 19 | Demo seed writes models directly in one transaction, then reconciles | Spec + Agent | Past timestamps and no background jobs racing history; rerun changes nothing | Seed does not exercise the services |
| 20 | Removed the Dockerfile and Thruster | Agent | Render's Ruby runtime uses neither | Regenerate if moving to Fly.io |
| 21 | Removed live polling | Agent | With a weekly close, nothing changes seconds after a purchase; the demo button invests in the request | No live update if the background job runs while you watch |
| 22 | Strict Content Security Policy; charts drawn from a Stimulus controller | Agent | Chartkick's view helper emits inline script and styles that the policy blocks | A little custom JavaScript |
| 23 | CSP nonce kept per session rather than per request | Agent | Turbo keeps the first page's policy across visits | Weaker than a fresh nonce each request |
| 24 | Signup says when an email is already taken | Agent | No email delivery to do it privately | Reveals that an account exists |
| 25 | Weekly pool (Mon to Sun, Eastern) replaces the $5 threshold | Me | Matches how I want to save | The spec's $5 rule and enqueueing a job right after each purchase |
| 26 | Weekly cap the user sets ($1 to $100, default $20); the round-up that crosses it is trimmed | Me (trimming: Agent) | Spending can't exceed the plan | The database can no longer require amount = base x multiplier, only <= |
| 27 | A refunded, not yet invested round-up gives cap room back | Agent | It was never saved | Cap depends on refunds |
| 28 | User picks the ETF (XEQT, VFV, XBAL), applied at close time | Me (timing: Agent) | Simple: one choice for the whole pool | Changing it on Sunday moves the whole week |
| 29 | The demo buys automatically at a mock price; "Close week now" button | Me + Agent | A reviewer can't wait until Sunday | A real version needs a partner to debit and trade |
| 30 | Real product only with a financial institution partner; we never hold money | Me | We can't legitimately hold funds or place trades | See `docs/ROADMAP.md` |

## Problems hit and how they were fixed

1. **The spec's association does not boot.** `belongs_to :transaction` raises `ArgumentError`:
   it would override `ActiveRecord#transaction`, the method that opens database transactions.
   Fix: `belongs_to :purchase, class_name: "Transaction", foreign_key: :transaction_id`.
2. **The spec's calculator accepted a Float.** `[1, 2, 3].include?(2.0)` is true in Ruby, so a
   multiplier of `2.0` would return Float money. Fix: also require `is_a?(Integer)`.
3. **A concurrency test that lied.** With the lock removed, the double-sweep test still passed,
   because a user's first sweep was stopped by the unique index on `holdings` instead. The index
   does nothing once the holding exists. Fix: start the test with an existing holding.
4. **A second test that lied.** "Sweep wins over refund" ended in the same final state with or
   without the lock. Fix: assert what the refund observed, not only the end state.
5. **The same test timed out even though the lock worked.** Active Record's query cache kept
   returning the first answer while polling `pg_stat_activity`. Fix: wrap the poll in `uncached`.
6. **Job threads outgrew the database pool.** Booting production warned that the pool (3) was
   smaller than Solid Queue needs (5), because `RAILS_MAX_THREADS` also sized the pool.
   Fix: a separate `DB_POOL` setting.
7. **Empty login crashed.** `POST /session` with no parameters raised `ArgumentError` from
   `authenticate_by` (a 500). It now returns 422.
8. **Login redirected to a POST URL.** The generated auth code remembered any URL, including POSTs,
   as the place to return to. It now remembers only GET and HEAD.
9. **Chart lines hid each other.** While the price was flat, "value" covered "invested".
   Invested is now dashed and drawn on top.
