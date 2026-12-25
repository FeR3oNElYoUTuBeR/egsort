# VORTX settlement

One callable, one job: freeze a season's standings, then pay the prize table into
the players' balances exactly once. He calls it from the admin panel he builds
later; it also runs by hand.

```
npm --prefix admin install
VORTX_ADMIN_KEY=~/.vortx/vortx-admin-service-account.json node admin/settle.mjs --season s1 --dry-run
node admin/settle.mjs --season s1
npm --prefix admin test          # the prize-table checks, no key needed
```

## The key

A Firebase service account key, Admin SDK. It is the most sensitive object in
this project: whoever holds it can write any balance. It lives outside the repo,
at `$VORTX_ADMIN_KEY` or `~/.vortx/vortx-admin-service-account.json`. If it is
missing the unit refuses to run and says where it looked. There is no fallback to
his own account.

Never put it in the source archive that goes to Drive, and never in the repo.

## What it does, in order

1. Reads `config/app` and checks the prize table. A table that does not add up to
   `prize_pool`, that is not non-increasing, or that holds a non-number is
   refused outright - no freeze, no payout.
2. Refuses to run again if `seasons/<id>.status == "paid"`. Pay twice, pay once.
3. Freezes: reads `board/<id>/entries` once, sorts by stars, writes
   `seasons/<id>/standings/final`. Every payout comes from that frozen copy, so a
   player editing his star count after the freeze changes nothing.
4. Pays each winner in one transaction: a `payouts/<season>_<rank>` document and
   a coin increment on `game/<uid>`. The payout document is the idempotency key -
   a re-run finds it and skips.
5. Marks the season paid.

## The hold, which is where a payout and a withdrawal meet

A payout ADDS to a balance. A withdrawal hold RESERVES part of it and refuses
every balance write from the app until the claim is settled or cancelled. Adding
money behind a lock does not open the lock, so this unit pays through the Admin
SDK (which bypasses rules) and deliberately does not touch `hold_id`. The player
stays locked until the console settles or cancels his claim - the state he was
already in. Every winner paid who still has an open claim is listed in the
output, so the payout and the withdrawal cannot pass each other unnoticed.

Clearing a lock is a separate, explicit act: `--release-hold <uid>`.

## Withdrawals and the 14-day condition

The withdrawal screen never mentions it. A claim is written exactly as before and
always succeeds - the rules do not reject a claim on account age, because a screen
that breaks on submit is worse than any condition. After the claim exists, the
app shows one line with the days remaining, counted from the account document's
own creation time in the database, not from the phone's clock.

The condition is enforced where payment is decided:

```
node admin/claims.mjs
```

lists every pending claim with the account's age, the days remaining, whether it
is ready to pay, and any shortfall between the claim and the live balance. It
reads and prints; it pays nothing and changes nothing.

## Payouts are manual

He pays himself. Nothing in this project transfers money, calls a wallet or
payout API, or touches a payment rail. The flow is three steps and a person is in
the middle of every one:

```
node admin/payout.mjs
```

prints the payout request: every open claim, oldest first, with the player, the
amount in the unit and in EGP at the peg, and the method and number the player
entered. That is the list he works through. He sends the money from his own
Vodafone Cash or InstaPay app.

```
node admin/payout.mjs --paid <claimId> --receipt <ref> [--by <name>]
node admin/payout.mjs --paid <claimId> --receipt <ref> --by <name> --commit
```

records that he paid it. Without `--commit` it prints what it would write and
writes nothing.

**A claim cannot be marked paid without a receipt reference.** There is no
default and no flag that skips it: an empty or three-character receipt is
refused and the command exits non-zero. A paid claim with no reference cannot be
reconciled against his phone's statement, so the record is worth nothing.

With `--commit`, one transaction does three things: the claim gets `status:
"paid"`, `paid_at`, the receipt, who paid it and the EGP it was worth; the
player's balance goes down by the claimed amount; the hold comes off. Then the
qualifying-day count goes back to zero, because the days are spent by the
payment.

A claim whose live balance has fallen below the claimed amount is refused rather
than paid short.

The app reads the same claim documents into the two logs in Settings, so a claim
marked paid here shows there as paid, with its receipt.
