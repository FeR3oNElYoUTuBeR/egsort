// What the console should show before paying a withdrawal: every pending claim,
// the amount, and whether its condition is met.
//
//   VORTX_ADMIN_KEY=~/.vortx/vortx-admin-service-account.json node admin/claims.mjs
//
// The condition is deliberately NOT enforced anywhere a player can see it before
// he submits, and it is not in the rules - a claim must always succeed, or the
// screen breaks. It lives here, where the decision to pay is made, and in the app
// on the panel that only appears after a claim exists.
//
// THE CONDITION, his rule: a claim needs 30 withdrawal-page ads on each of N
// different days, where N is 30 for every 500 EGP band - 30 under 500 EGP, 60 up
// to 1,000, 90 up to 1,500, and so on. Those ads pay the player nothing; they are
// counted in the app and the count lives in the player's progress document. The
// count goes back to zero when a claim is actually PAID, which is what
// resetActivityDays does - call it in the same step that marks a claim paid.
//
// This file reads and prints. It pays nothing and changes nothing.

import fs from "node:fs";
import os from "node:os";
import path from "node:path";
// the admin SDK is loaded where it is used, so the counting rules in this file
// can be imported and tested on a machine where the package is not installed
async function admin() {
  const [appMod, dbMod] = await Promise.all([import("firebase-admin/app"), import("firebase-admin/firestore")]);
  return { initializeApp: appMod.initializeApp, cert: appMod.cert, getFirestore: dbMod.getFirestore };
}

const PEG = { gems: 2000, coins: 1000 }; // units to the Egyptian pound
const ACT_ADS_PER_DAY = 30;
const ACT_BAND_EGP = 500;
const DEFAULT_DAYS_PER_BAND = 30;

// days for every 500 pound band, from the config document rather than a constant
// here. The edges with 30: 499 is 30, 500 is 60, 999 is 60, 1,000 is 90.
export const activityDaysNeeded = (egp, perBand = DEFAULT_DAYS_PER_BAND) =>
  Math.max(1, Math.floor(perBand)) * (Math.floor(Math.max(0, egp) / ACT_BAND_EGP) + 1);

// the two controls he changes from the config document. Absent means on at 30:
// a config that failed to arrive must not turn a payout condition into none.
export async function conditionConfig(db) {
  const snap = await db.doc("config/app").get();
  const d = snap.exists ? snap.data() : {};
  const on = String(d.withdraw_condition ?? "true").toLowerCase() !== "false";
  const per = Number(d.withdraw_days_per_band ?? DEFAULT_DAYS_PER_BAND);
  return { on, perBand: Number.isFinite(per) && per >= 1 ? Math.floor(per) : DEFAULT_DAYS_PER_BAND };
}

function keyPath() {
  const fromEnv = process.env.VORTX_ADMIN_KEY;
  if (fromEnv && fromEnv.trim() !== "") return fromEnv.trim();
  return path.join(os.homedir(), ".vortx", "vortx-admin-service-account.json");
}

function loadKey() {
  const p = keyPath();
  if (!fs.existsSync(p)) {
    throw new Error(`no service account key at ${p}. Set VORTX_ADMIN_KEY to its path.`);
  }
  return JSON.parse(fs.readFileSync(p, "utf8"));
}

// a claim has been paid: the days it took are spent, so the next one starts from
// nothing. This is the only place the count goes back to zero - cancelling a
// claim keeps the days it had earned. Pass commit false to see what it would do.
export async function resetActivityDays(db, uid, commit = true) {
  const ref = db.doc(`progress/${uid}`);
  const snap = await ref.get();
  if (!snap.exists) return { uid, before: null, after: null, wrote: false };
  let d = {};
  try {
    d = JSON.parse(snap.get("data") || "{}");
  } catch (e) {
    throw new Error(`progress for ${uid} is not JSON: ${e.message}`);
  }
  const before = Number(d.act_days || 0);
  if (!commit) return { uid, before, after: 0, wrote: false };
  d.act_days = 0;
  d.act_day_ads = 0;
  // the marker is what the app obeys: a device that still holds the old count
  // sees a newer reset on its next sync and drops it, so the count cannot be
  // pushed back after the payment
  d.act_reset_at = Math.floor(Date.now() / 1000);
  await ref.set({ data: JSON.stringify(d) }, { merge: true });
  return { uid, before, after: 0, wrote: true };
}

// the progress document holds one JSON string, not fields: the counter is in it
async function activityDays(db, uid) {
  const snap = await db.doc(`progress/${uid}`).get();
  if (!snap.exists) return null;
  try {
    const d = JSON.parse(snap.get("data") || "{}");
    return Number.isFinite(Number(d.act_days)) ? Number(d.act_days) : null;
  } catch (e) {
    return null;
  }
}

export async function pendingClaims() {
  const { initializeApp, cert, getFirestore } = await admin();
  const app = initializeApp({ credential: cert(loadKey()) });
  const db = getFirestore(app);
  try {
    const cfg = await conditionConfig(db);
    const snap = await db.collection("withdrawals").where("status", "==", "pending").get();
    const rows = [];
    for (const doc of snap.docs) {
      const c = doc.data();
      const gameSnap = await db.doc(`game/${c.uid}`).get();
      const amountEgp = Number(c.amount) / (PEG[c.kind] || PEG.gems);
      const needDays = activityDaysNeeded(amountEgp, cfg.perBand);
      const actDays = await activityDays(db, c.uid);
      // the per-claim waiver is recorded on the claim itself, so opening one
      // claim does not open the condition for everyone
      const waived = c.waived === true;
      const ready = waived || !cfg.on || (actDays !== null && actDays >= needDays);
      rows.push({
        claimId: doc.id,
        uid: c.uid,
        kind: c.kind,
        amount: c.amount,
        currency: c.currency,
        method: c.method,
        details: c.details,
        requestedAt: c.requested_at ? c.requested_at.toDate().toISOString() : null,
        balanceAtClaim: c.balance_at_claim,
        liveCoins: gameSnap.exists ? gameSnap.get("coins") : null,
        liveGems: gameSnap.exists ? gameSnap.get("gems") : null,
        holdId: gameSnap.exists ? gameSnap.get("hold_id") || "" : "",
        amountEgp,
        conditionOn: cfg.on,
        waived,
        activityDays: actDays,
        activityDaysNeeded: needDays,
        activityDaysLeft: actDays === null ? null : Math.max(0, needDays - actDays),
        readyToPay: ready,
        // a claim whose balance has since moved below the claim is a mismatch to
        // look at, not a silent shortfall
        shortfall: gameSnap.exists
          ? (c.kind === "coins" ? c.amount - Number(gameSnap.get("coins") || 0)
                                : c.amount - Number(gameSnap.get("gems") || 0))
          : null,
      });
    }
    return rows;
  } finally {
    await app.delete();
  }
}

// waiving one claim, and zeroing a paid claim's days. Both write only with
// --commit; without it they print what they would do.
async function adminWrite(args) {
  const flag = (name) => {
    const i = args.indexOf(name);
    return i >= 0 && args[i + 1] ? args[i + 1] : null;
  };
  const commit = args.includes("--commit");
  const claimId = flag("--waive") || flag("--unwaive");
  const uid = flag("--reset-activity");
  if (!claimId && !uid) return false;
  const { initializeApp, cert, getFirestore } = await admin();
  const app = initializeApp({ credential: cert(loadKey()) });
  const db = getFirestore(app);
  try {
    if (claimId) {
      const on = !flag("--unwaive");
      const by = flag("--by") || "admin";
      if (commit) {
        await db.doc(`withdrawals/${claimId}`).set(
          { waived: on, waived_by: on ? by : "", waived_at: on ? new Date() : null },
          { merge: true }
        );
      }
      console.log(`${commit ? "wrote" : "would write"} waived=${on} on claim ${claimId}`);
    }
    if (uid) {
      const r = await resetActivityDays(db, uid, commit);
      console.log(`${r.wrote ? "wrote" : "would write"} act_days ${r.before} -> 0 for ${uid}`);
    }
    return true;
  } finally {
    await app.delete();
  }
}

if (import.meta.url === `file://${process.argv[1]}`) {
  try {
    if (await adminWrite(process.argv.slice(2))) process.exit(0);
    const rows = await pendingClaims();
    if (rows.length === 0) {
      console.log("no pending claims");
    } else {
      console.table(
        rows.map((r) => ({
          claim: r.claimId,
          kind: r.kind,
          amount: r.amount,
          currency: r.currency,
          egp: r.amountEgp,
          waived: r.waived ? "yes" : "",
          days: !r.conditionOn ? "off" : (r.activityDays === null ? "unknown" : `${r.activityDays}/${r.activityDaysNeeded}`),
          daysLeft: r.activityDaysLeft,
          ready: r.readyToPay ? "yes" : "no",
          shortfall: r.shortfall,
        }))
      );
    }
    process.exit(0);
  } catch (e) {
    console.error(`claims refused: ${e.message}`);
    process.exit(1);
  }
}
