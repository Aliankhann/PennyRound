# PennyRound: decisions and interview notes

A working log. "Spec" = came from the build spec. "Agent" = chosen by Claude while building
(review these; change any you disagree with). "You" = your call.

## How this was built (say this honestly)
The build spec was written up front. Claude (an AI coding agent) implemented it with parallel
sub-agents under one integrator. Your part is reviewing, running it, and being able to defend
each choice below. Don't claim to have hand-written what you didn't.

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

## Issues we actually hit

1. **The spec's association does not boot.** `belongs_to :transaction` raises `ArgumentError`:
   it would override `ActiveRecord#transaction`, the method that opens database transactions.
   Fix: `belongs_to :purchase, class_name: "Transaction", foreign_key: :transaction_id`.
2. **Toolchain (environment, not the app).** The build machine had Ruby 3.3 and could not reach the
   official Ruby download host; 3.4 came from conda-forge, which then needed its own C compiler to
   build native gems. Not worth telling in an interview.
