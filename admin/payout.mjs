// The payout request, and the one place a claim is marked paid.
//
// He pays himself. Nothing here transfers money, calls a wallet API or touches a
// payment rail: this unit prints the list he works through, and then records the
// receipt he comes back with. The transfer happens in his own Vodafone Cash or
// InstaPay app, by his hand.
//
//   node admin/payout.mjs                       the list, as a work queue
//   node admin/payout.mjs --paid <claimId> --receipt <ref> [--by <name>]
//   node admin/payout.mjs --paid <claimId> --receipt <ref> --commit
//
// Without --commit nothing is written; it prints exactly what it would write.
//
// A CLAIM CANNOT BE MARKED PAID WITHOUT A RECEIPT. There is no default, no
// empty-string pass and no flag that skips it: a paid claim with no reference is
// a claim that cannot be reconciled against his phone's statement, so the write
// is refused and the process exits non-zero. That refusal is the feature.
//
// Marking paid does four things in one transaction, and then one more:
//   1. the claim gets status "paid", paid_at, the receipt, who paid it and the
//      EGP it was worth at the peg - the claim document is the record
//   2. the player's balance goes DOWN by the claimed amount, because the claim
//      was a reservation against it and the money has now left
//   3. the hold comes off (hold_id "", hold_amount 0), which is what unlocks the
//      player's balance for the next claim
//   4. the qualifying-day count goes back to zero (resetActivityDays), because
//      his rule is that the days are spent by the payment
// A claim whose live balance has fallen below the claimed amount is refused, not
// paid short: that is a mismatch to look at, not a rounding.

import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { activityDaysNeeded, conditionConfig, resetActivityDays } from "./claims.mjs";
import { PEG, requireReceipt, egpOf } from "./payout-rules.mjs";

export { requireReceipt, egpOf };

// the admin SDK is loaded where it is used, not at the top of the file, so the
// rules that need no database - above all the receipt refusal - still run and
// still say their piece on a machine where the package is not installed yet
async function admin() {
  const [appMod, dbMod] = await Promise.all([import("firebase-admin/app"), import("firebase-admin/firestore")]);
  return { initializeApp: appMod.initializeApp, cert: appMod.cert, getFirestore: dbMod.getFirestore, FieldValue: dbMod.FieldValue };
}

function keyPath() {
  const fromEnv = process.env.VORTX_ADMIN_KEY;
  if (fromEnv && fromEnv.trim() !== "") return fromEnv.trim();
  return path.join(os.homedir(), ".vortx", "vortx-admin-service-account.json");
}

function loadKey() {
  const p = keyPath();
  if (!fs.existsSync(p)) {
    throw new Error(
      `no service account key at ${p}. Set VORTX_ADMIN_KEY to its path. ` +
        `This unit refuses to run without it and never falls back to a player account.`
    );
  }
  const raw = JSON.parse(fs.readFileSync(p, "utf8"));
  if (!raw.project_id || !raw.client_email || !raw.private_key) {
    throw new Error(`${p} is not a service account key (project_id / client_email / private_key missing)`);
  }
  return raw;
}

// what he works through: every open claim, oldest first, with everything he
// needs to make the transfer without opening the database
export async function payoutRequests(db) {
  const cfg = await conditionConfig(db);
  const snap = await db.collection("withdrawals").where("status", "==", "pending").get();
  const rows = [];
  for (const doc of snap.docs) {
    const c = doc.data();
    const gameSnap = await db.doc(`game/${c.uid}`).get();
    const game = gameSnap.exists ? gameSnap.data() : {};
    const amount = Number(c.amount || 0);
    const egp = egpOf(c.kind, amount);
    const needDays = activityDaysNeeded(egp, cfg.perBand);
    const actDays = await activityDays(db, c.uid);
    const live = c.kind === "coins" ? Number(game.coins || 0) : Number(game.gems || 0);
    const waived = c.waived === true;
    const ready = waived || !cfg.on || (actDays !== null && actDays >= needDays);
    rows.push({
      claimId: doc.id,
      uid: c.uid,
      player: String(game.email || "") || c.uid,
      method: String(c.method || ""),
      account: String(c.details || ""),
      kind: c.kind,
      amount,
      egp,
      requestedAt: c.requested_at && c.requested_at.toDate ? c.requested_at.toDate() : null,
      conditionOn: cfg.on,
      waived,
      days: actDays,
      daysNeeded: needDays,
      ready,
      live,
      shortfall: live < amount ? amount - live : 0,
    });
  }
  rows.sort((a, b) => (a.requestedAt?.getTime() || 0) - (b.requestedAt?.getTime() || 0));
  return rows;
}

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

export async function markPaid({ claimId, receipt, by = "admin", commit = false } = {}) {
  const ref = requireReceipt(receipt);
  const { initializeApp, cert, getFirestore, FieldValue } = await admin();
  const app = initializeApp({ credential: cert(loadKey()) });
  const db = getFirestore(app);
  try {
    const claimRef = db.doc(`withdrawals/${claimId}`);
    const before = await claimRef.get();
    if (!before.exists) throw new Error(`no claim ${claimId}`);
    const c = before.data();
    if (c.status !== "pending") throw new Error(`claim ${claimId} is ${c.status}, not pending`);
    if (String(c.receipt || "") !== "") throw new Error(`claim ${claimId} already carries receipt ${c.receipt}`);

    const amount = Number(c.amount || 0);
    if (!(amount > 0)) throw new Error(`claim ${claimId} has no amount`);
    const egp = egpOf(c.kind, amount);
    const gameRef = db.doc(`game/${c.uid}`);
    const gameSnap = await gameRef.get();
    if (!gameSnap.exists) throw new Error(`no balance document for ${c.uid}`);
    const game = gameSnap.data();
    const field = c.kind === "coins" ? "coins" : "gems";
    const live = Number(game[field] || 0);
    if (live < amount) {
      throw new Error(
        `claim ${claimId} asks for ${amount} ${c.kind} but the balance is ${live}: ` +
          `that is a ${amount - live} shortfall, refused rather than paid short`
      );
    }

    const plan = {
      claimId,
      uid: c.uid,
      player: String(game.email || "") || c.uid,
      kind: c.kind,
      amount,
      egp,
      receipt: ref,
      paidBy: by,
      balanceBefore: live,
      balanceAfter: live - amount,
      clearsHold: String(game.hold_id || ""),
      resetsDaysFor: c.uid,
    };
    if (!commit) return { commit: false, plan };

    await db.runTransaction(async (tx) => {
      const [cs, gs] = await Promise.all([tx.get(claimRef), tx.get(gameRef)]);
      const cd = cs.data() || {};
      const gd = gs.data() || {};
      if (cd.status !== "pending") throw new Error(`claim ${claimId} changed to ${cd.status} while paying`);
      if (String(cd.receipt || "") !== "") throw new Error(`claim ${claimId} gained a receipt while paying`);
      const now = Number(gd[field] || 0);
      if (now < amount) throw new Error(`balance for ${c.uid} fell to ${now}, below the claim of ${amount}`);
      tx.set(
        claimRef,
        {
          status: "paid",
          paid_at: FieldValue.serverTimestamp(),
          receipt: ref,
          paid_by: by,
          paid_egp: egp,
        },
        { merge: true }
      );
      tx.update(gameRef, {
        [field]: FieldValue.increment(-amount),
        hold_id: "",
        hold_amount: 0,
        updated_at: FieldValue.serverTimestamp(),
      });
    });

    // the days it took are spent: this is the only place they go back to zero
    const reset = await resetActivityDays(db, c.uid, true);
    return { commit: true, plan, reset };
  } finally {
    await app.delete();
  }
}

function arg(argv, name) {
  const i = argv.indexOf(name);
  return i >= 0 && argv[i + 1] ? argv[i + 1] : null;
}

if (import.meta.url === `file://${process.argv[1]}`) {
  const argv = process.argv.slice(2);
  const claimId = arg(argv, "--paid");
  try {
    if (claimId) {
      const out = await markPaid({
        claimId,
        receipt: arg(argv, "--receipt"),
        by: arg(argv, "--by") || "admin",
        commit: argv.includes("--commit"),
      });
      if (!out.commit) {
        console.log("dry run: nothing written. Add --commit to write this:");
        console.log(JSON.stringify(out.plan, null, 2));
      } else {
        console.log(`paid claim ${out.plan.claimId} to ${out.plan.player}`);
        console.log(
          `${out.plan.amount} ${out.plan.kind} = ${out.plan.egp} EGP, receipt ${out.plan.receipt}, ` +
            `balance ${out.plan.balanceBefore} -> ${out.plan.balanceAfter}`
        );
        console.log(`hold ${out.plan.clearsHold || "(none)"} cleared, qualifying days ${out.reset.before} -> 0`);
      }
      process.exit(0);
    }

    const { initializeApp, cert, getFirestore } = await admin();
    const app = initializeApp({ credential: cert(loadKey()) });
    const db = getFirestore(app);
    const rows = await payoutRequests(db);
    await app.delete();
    if (rows.length === 0) {
      console.log("no open claims: nothing to pay");
      process.exit(0);
    }
    console.log(`${rows.length} open claim${rows.length === 1 ? "" : "s"}, oldest first. Pay by hand, then mark each one paid:`);
    console.log("");
    rows.forEach((r, i) => {
      const when = r.requestedAt ? r.requestedAt.toISOString().slice(0, 16).replace("T", " ") : "no date";
      const state = r.shortfall > 0 ? `SHORT ${r.shortfall}` : r.ready ? "ready" : `waiting (${r.days ?? "?"}/${r.daysNeeded} days)`;
      console.log(`${i + 1}. ${r.claimId}`);
      console.log(`   player   ${r.player}`);
      console.log(`   amount   ${r.amount} ${r.kind} = ${r.egp} EGP`);
      console.log(`   send to  ${r.method}: ${r.account}`);
      console.log(`   asked    ${when}   condition: ${r.conditionOn ? (r.waived ? "waived" : state) : "off"}`);
      console.log("");
    });
    console.log("mark one paid: node admin/payout.mjs --paid <claimId> --receipt <ref> [--by <name>] --commit");
    process.exit(0);
  } catch (e) {
    console.error(`payout refused: ${e.message}`);
    process.exit(1);
  }
}
