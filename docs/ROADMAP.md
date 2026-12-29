# From demo to product

Today PennyRound is a simulator: you type purchases in, prices are made up, and no money moves.
This is the plan for making it real. Anything about regulation is our understanding and must be
confirmed with a partner and a lawyer before we rely on it.

## Stage 1: an app (no money yet, no partner needed)

1. Installable web app (PWA) from the existing Rails pages.
2. Native iOS and Android shells with Hotwire Native, reusing the same screens.
3. Weekly summary notification.
4. Optional real purchase data: CSV import, or an iPhone Shortcuts automation for Apple Pay taps
   (untested; needs a per-user secret token).

This stage proves people want it, which is what a partner will ask.

## Stage 2: with a financial institution

The ideal partner is one bank or credit union that issues the card **and** has an investing arm.
Then purchases, the chequing account and the brokerage account are all in one place.

| Job | Who does it |
|---|---|
| Know the customer, open accounts, consent, anti-money-laundering | Partner |
| Hold money and securities | Partner |
| Send card transactions in real time | Partner (card processor webhooks) |
| Debit the customer and place the ETF order | Partner |
| Round-up rules, weekly cap, ETF preference, what the user sees | PennyRound |

### How a week works

1. A card purchase event arrives. We work out the round-up, counted against the weekly cap.
2. The partner moves that amount straight into the customer's TFSA as cash. Many tiny moves are
   felt less than one large weekly withdrawal, which is the point of the product.
3. At the end of the week the partner uses that cash to buy the customer's chosen ETF.
4. When the order fills, we record the real price and shares.

The partner holds the money the whole time; PennyRound never does.

This needs the card, the TFSA and the brokerage at the **same** institution, so that each tiny move
is an internal transfer. With outside banks, a debit per purchase would likely cost more than it
moves, and a single weekly debit would be the fallback.

Things to settle with the partner: money moved into a TFSA counts toward contribution room; what
happens to a round-up if the purchase is refunded after the money has moved; and fees per transfer.

Wealthsimple offered card round-ups until April 2025
([their notice](https://help.wealthsimple.com/hc/en-ca/articles/12149554650139-Roundup-for-your-chequing-account-feature-discontinued)).
We are not affiliated with them; they are used as an example of a partner that has these pieces.

### What changes in the code

| Today | Real version |
|---|---|
| Typed purchases | Signed webhooks, de-duplicated by the card network's transaction id (our `external_id`) |
| Sweep is instant and always succeeds | States: collected → debit requested → debit settled → order placed → filled, with failures |
| Mock price table | Fill price and quantity reported by the partner |
| Holding updated by us | Partner is the record; we reconcile against it daily |
| One table of sweeps | Append-only double-entry ledger |
| Refund cancels a pending round-up | Also: refunds after debit, partial refunds, disputes |
| Email and password | Partner sign-in, two-factor, encryption of personal data |

What carries over: integer cents, one lock per user, safe retries, and the weekly cap.

### Cases to design before launch

- Debit bounces for lack of funds: mark the week failed, do not buy, do not silently retry into overdraft.
- Market closed on Monday: queue the order for the next trading day.
- The call to the partner times out: retry with the same idempotency key, then check status.
- Customer pauses or leaves mid-week: discard the uncollected pool.
- Partner's records disagree with ours: stop, alert, and treat theirs as correct.

## What we would offer a partner

More customers holding investments, small regular deposits, and a reason to use their card.
We should measure that in Stage 1 and not assume it.

## Questions for a first partner meeting

- Can you send card authorizations and settlements as events? How are refunds sent?
- Do you support fractional ETF orders through an API, and in which account types (TFSA, FHSA)?
- Who is the registered dealer, and what may our screens say without being advice?
- What are the fees per debit and per order, and who pays them on a $5 week?
- What security review do you require, and where must data be stored?
