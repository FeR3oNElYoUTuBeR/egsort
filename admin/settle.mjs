// VORTX season settlement. One callable, one job: freeze a season's standings,
// then pay the prize table into the players' balances exactly once.
//
// This runs on his machine, not in the app and not on a phone. It is meant to be
// called from the admin panel he builds later, and it is also runnable by hand:
//
//   VORTX_ADMIN_KEY=/path/to/vortx-admin-service-account.json node admin/settle.mjs --season s1 --dry-run
//   node admin/settle.mjs --season s1
//
// The key: a Firebase service account key, Admin SDK. It is the most sensitive
// object in this project - whoever holds it can write any balance - so it lives
// outside the repo, its path comes from the environment or from
// ~/.vortx/vortx-admin-service-account.json, and if it cannot be found this
// refuses to run. There is no fallback to his own account and no code path that
// authenticates as a player.
//
// WHY ADMIN SDK AND NOT A CLIENT: the balance rules let a player touch only his
// own document, so paying 100 winners as him is impossible without putting a
// balance-write capability in the ruleset, reachable from the internet. The key
// on his machine is the smaller surface.
//
// THE HOLD, which is the one case where a season payout and a withdrawal meet:
// a payout ADDS to a balance; a withdrawal hold RESERVES part of it and refuses
// every balance write until the claim is settled or cancelled. Adding money
// behind a lock does not open the lock, so this unit pays through the Admin SDK
// (which bypasses rules) and deliberately does NOT touch hold_id. The player
// stays locked until the console settles or cancels his claim, which is the same
// state he was already in. Every winner paid who still has an open claim is
// listed in the output so the payout and the withdrawal cannot pass each other
// unnoticed.

import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { initializeApp, cert } from "firebase-admin/app";
import { getFirestore, FieldValue } from "firebase-admin/firestore";
import { checkTable } from "./table.mjs";

const KEY_ENV = "VORTX_ADMIN_KEY";
const KEY_DEFAULT = path.join(os.homedir(), ".vortx", "vortx-admin-service-account.json");

function keyPath() {
  const fromEnv = process.env[KEY_ENV];
  if (fromEnv && fromEnv.trim() !== "") return fromEnv.trim();
  return KEY_DEFAULT;
}

function loadKey() {
  const p = keyPath();
  if (!fs.existsSync(p)) {
    throw new Error(
      `no service account key at ${p}. Set ${KEY_ENV} to its path. ` +
        `This unit refuses to run without it and never falls back to a player account.`
    );
  }
  const raw = JSON.parse(fs.readFileSync(p, "utf8"));
  if (!raw.project_id || !raw.client_email || !raw.private_key) {
    throw new Error(`${p} is not a service account key (project_id / client_email / private_key missing)`);
  }
  return raw;
}

function args(argv) {
  const out = { season: "s1", dryRun: false, releaseHold: "" };
  for (let i = 2; i < argv.length; i++) {
    const a = argv[i];
    if (a === "--season") out.season = argv[++i];
    else if (a === "--dry-run") out.dryRun = true;
    else if (a === "--release-hold") out.releaseHold = argv[++i]; // a uid, explicit
    else throw new Error(`unknown argument ${a}`);
  }
  return out;
}

export async function settleSeason({ season, dryRun = false, releaseHold = "" } = {}) {
  const app = initializeApp({ credential: cert(loadKey()) });
  const db = getFirestore(app);
  const report = {
    season,
    dryRun,
    frozen: false,
    alreadySettled: false,
    tableSum: 0,
    paid: [],
    skipped: [],
    openClaims: [],
    releasedHold: null,
    errors: [],
  };

  try {
    // 1. the table
    const cfgSnap = await db.doc("config/app").get();
    if (!cfgSnap.exists) throw new Error("config/app does not exist, so there is no prize table to pay");
    const cfg = cfgSnap.data();
    const table = cfg.prize_table;
    const pool = cfg.prize_pool;
    const checked = checkTable(table, pool);
    if (!checked.ok) throw new Error(`refusing to settle: ${checked.why}`);
    report.tableSum = checked.sum;

    const seasonRef = db.doc(`seasons/${season}`);
    const seasonSnap = await seasonRef.get();
    const seasonData = seasonSnap.exists ? seasonSnap.data() : {};

    // 2. pay twice, pay once: a season that is already paid is not paid again
    if (seasonData.status === "paid") {
      report.alreadySettled = true;
      return report;
    }

    // 3. freeze: the standings are read from the board ONCE and written down.
    // From here the payouts come from the frozen copy, never from the live board,
    // so a player editing his star count after the freeze changes nothing.
    const standingsRef = seasonRef.collection("standings").doc("final");
    let standings = null;
    const standingsSnap = await standingsRef.get();
    if (standingsSnap.exists) {
      standings = standingsSnap.data().rows || [];
    } else {
      const entries = await db.collection(`board/${season}/entries`).get();
      const rows = [];
      entries.forEach((d) => {
        const v = d.data();
        rows.push({ uid: d.id, name: String(v.name || ""), stars: Number(v.stars || 0) });
      });
      rows.sort((a, b) => b.stars - a.stars || a.uid.localeCompare(b.uid));
      standings = rows.slice(0, table.length);
      report.frozen = true;
      if (!dryRun) {
        await standingsRef.set({
          frozen_at: FieldValue.serverTimestamp(),
          season,
          count: standings.length,
          rows: standings,
        });
      }
    }

    // 4. pay, one transaction per winner, keyed by season and rank so a re-run
    // finds the payout already there and skips it
    for (let i = 0; i < standings.length; i++) {
      const rank = i + 1;
      const prize = Number(table[i] || 0);
      if (prize <= 0) continue;
      const row = standings[i];
      const payoutRef = db.doc(`payouts/${season}_${rank}`);
      const gameRef = db.doc(`game/${row.uid}`);

      const result = await db.runTransaction(async (tx) => {
        const existing = await tx.get(payoutRef);
        if (existing.exists) return { status: "already-paid" };
        const gameSnap = await tx.get(gameRef);
        if (!gameSnap.exists) return { status: "no-account" };
        const g = gameSnap.data();
        const openClaim = g.hold_id && String(g.hold_id) !== "";
        if (!dryRun) {
          // the balance is written here, by the Admin SDK. The hold, if there is
          // one, is left exactly as it is: a payout adds, a hold reserves, and
          // adding money behind a lock does not open the lock.
          // the prize table is in EGP and the balance is in coins, at 1,000 coins
          // to the pound. The Admin SDK bypasses the rules, which is the only way
          // this can work: a client coin write is capped at 100,000 and a 1,000
          // EGP prize is a million coins.
          tx.update(gameRef, { coins: FieldValue.increment(prize * 1000) });
          tx.set(payoutRef, {
            uid: row.uid,
            season,
            rank,
            amount: prize,
            currency: "EGP",
            stars: row.stars,
            paid_at: FieldValue.serverTimestamp(),
            hold_at_payout: openClaim ? String(g.hold_id) : "",
          });
        }
        return { status: "paid", openClaim, holdId: openClaim ? String(g.hold_id) : "" };
      });

      if (result.status === "paid") {
        report.paid.push({ rank, uid: row.uid, amount: prize });
        if (result.openClaim) {
          report.openClaims.push({ rank, uid: row.uid, claimId: result.holdId, amount: prize });
        }
      } else {
        report.skipped.push({ rank, uid: row.uid, amount: prize, why: result.status });
      }
    }

    // 5. an explicit release, never automatic: he decides when a player's lock
    // comes off, and it is a separate act from paying him
    if (releaseHold && !dryRun) {
      const gRef = db.doc(`game/${releaseHold}`);
      await db.runTransaction(async (tx) => {
        const g = await tx.get(gRef);
        if (!g.exists) throw new Error(`no game document for ${releaseHold}`);
        tx.update(gRef, { hold_id: "", hold_amount: 0, updated_at: FieldValue.serverTimestamp() });
      });
      report.releasedHold = releaseHold;
    }

    // 6. mark the season paid, so a second run returns immediately
    if (!dryRun) {
      await seasonRef.set(
        {
          season,
          status: "paid",
          settled_at: FieldValue.serverTimestamp(),
          table_sum: checked.sum,
          paid_count: report.paid.length,
          total_paid: report.paid.reduce((a, b) => a + b.amount, 0),
          open_claims: report.openClaims,
        },
        { merge: true }
      );
    }
    return report;
  } finally {
    await app.delete();
  }
}

// runnable by hand
if (import.meta.url === `file://${process.argv[1]}`) {
  try {
    const a = args(process.argv);
    const report = await settleSeason(a);
    console.log(JSON.stringify(report, null, 2));
    if (report.openClaims.length > 0) {
      console.error(
        `\n${report.openClaims.length} winner(s) still hold an open withdrawal claim. ` +
          `They were paid and their lock is untouched - settle or cancel the claim in the console.`
      );
    }
    process.exit(0);
  } catch (e) {
    console.error(`settlement refused: ${e.message}`);
    process.exit(1);
  }
}
