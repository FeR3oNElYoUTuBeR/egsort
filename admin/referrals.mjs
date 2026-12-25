// Referrals: the counting pass.
//
//   node admin/referrals.mjs                what would count, and why (dry run)
//   node admin/referrals.mjs --commit       count them and pay the inviters
//
// His rule: an invite counts, and pays 500 gems to the inviter, only when the
// invited player has finished that day's tasks - every task EXCEPT the invite
// task, because otherwise the chain needs the friend to recruit three people
// before the first invite pays anything. Until then the invite is pending: it
// pays nothing, it counts for nothing on the leaderboard, and it counts for
// nothing on the "invite 3" task.
//
// WHY THIS RUNS HERE AND NOT IN THE APP. The condition is a fact about the
// invited player's day, and the app that says "my friend is done" is the friend's
// own phone. The same file that reads the progress document also writes the
// balance, through the Admin SDK, so the 500 is an increment on the server and
// never a number a client chose. That is the same path the season settlement and
// the withdrawal payment use. The alternative - a Cloud Function - needs the paid
// tier, which he has not agreed to.
//
// The progress document is written by the player's phone, so it is evidence, not
// proof. It is the best record there is in this project, and it is the record he
// asked to be used: "evaluated from what the backend records, not from a client
// claim". A referral that is counted here cannot be counted again: the payouts
// document is the idempotency key, and the referral's own status moves to
// counted.

import fs from "node:fs";
import os from "node:os";
import path from "node:path";

// the tasks a player must finish for an invite to count, minus the invite task
// itself. "videos" is marked unavailable in the app, so it cannot be required of
// anyone; if it goes live, add it here. This list must track the app's live tasks.
export const REQUIRED_TASKS = ["ads", "online", "whatsapp"];

const DEFAULT_REWARD = 500; // gems, matching App.PER_INVITE_REWARD
const TZ = "Africa/Cairo";

// the player's day, the same day the app calls today: midnight to midnight in
// Cairo, as YYYY-MM-DD. The app writes the same key into progress.task_day.
export function dayKey(at = new Date()) {
  const parts = new Intl.DateTimeFormat("en-CA", { timeZone: TZ, year: "numeric", month: "2-digit", day: "2-digit" }).format(at);
  return parts; // en-CA already formats as YYYY-MM-DD
}

// does this progress document show today's tasks finished, all but the invite?
export function tasksDone(progressJson, day) {
  let d = {};
  try {
    d = JSON.parse(progressJson || "{}");
  } catch (e) {
    return { done: false, why: "progress is not JSON" };
  }
  if (String(d.task_day || "") !== day) {
    return { done: false, why: `no tasks finished today (last day ${d.task_day || "none"})` };
  }
  const doneMap = d.task_done || {};
  const missing = REQUIRED_TASKS.filter((id) => doneMap[id] !== true);
  if (missing.length > 0) return { done: false, why: `waiting on ${missing.join(", ")}` };
  return { done: true, why: "every task done except the invite" };
}

function keyPath() {
  const fromEnv = process.env.VORTX_ADMIN_KEY;
  if (fromEnv && fromEnv.trim() !== "") return fromEnv.trim();
  return path.join(os.homedir(), ".vortx", "vortx-admin-service-account.json");
}

async function admin() {
  const [appMod, dbMod] = await Promise.all([import("firebase-admin/app"), import("firebase-admin/firestore")]);
  return { initializeApp: appMod.initializeApp, cert: appMod.cert, getFirestore: dbMod.getFirestore, FieldValue: dbMod.FieldValue };
}

function loadKey() {
  const p = keyPath();
  if (!fs.existsSync(p)) {
    throw new Error(
      `no service account key at ${p}. Set VORTX_ADMIN_KEY to its path. ` +
        `This unit refuses to run without it and never falls back to a player account.`
    );
  }
  return JSON.parse(fs.readFileSync(p, "utf8"));
}

export async function countReferrals({ commit = false, day = dayKey(), only = "" } = {}) {
  const { initializeApp, cert, getFirestore, FieldValue } = await admin();
  const app = initializeApp({ credential: cert(loadKey()) });
  const db = getFirestore(app);
  const out = { day, commit, reward: DEFAULT_REWARD, counted: [], waiting: [], alreadyPaid: [], errors: [] };
  try {
    const cfgSnap = await db.doc("config/app").get();
    const cfg = cfgSnap.exists ? cfgSnap.data() : {};
    const reward = Number(cfg.invite_reward ?? DEFAULT_REWARD);
    out.reward = Number.isFinite(reward) && reward > 0 ? Math.floor(reward) : DEFAULT_REWARD;

    const snap = await db.collection("referrals").where("status", "==", "pending").get();
    for (const doc of snap.docs) {
      const r = doc.data();
      const inviter = String(r.inviter || "");
      const invitee = String(r.invitee || doc.id);
      if (only && inviter !== only) continue;
      if (!inviter) {
        out.errors.push({ invitee, why: "referral has no inviter" });
        continue;
      }
      const paidRef = db.doc(`payouts/${invitee}`);
      if ((await paidRef.get()).exists) {
        out.alreadyPaid.push({ invitee, inviter });
        continue;
      }
      const progSnap = await db.doc(`progress/${invitee}`).get();
      const prog = progSnap.exists ? String(progSnap.get("data") || "") : "";
      const verdict = tasksDone(prog, day);
      const row = { invitee, inviter, name: String(r.name || ""), why: verdict.why };
      if (!verdict.done) {
        out.waiting.push(row);
        continue;
      }
      if (!commit) {
        out.counted.push({ ...row, wouldPay: out.reward });
        continue;
      }
      try {
        await db.runTransaction(async (tx) => {
          const [rs, ps] = await Promise.all([tx.get(doc.ref), tx.get(paidRef)]);
          const rd = rs.data() || {};
          if (rd.status !== "pending") throw new Error(`referral is ${rd.status}`);
          if (ps.exists) throw new Error("already paid");
          tx.set(
            doc.ref,
            { status: "counted", counted_at: FieldValue.serverTimestamp(), credited_gems: out.reward },
            { merge: true }
          );
          tx.update(db.doc(`game/${inviter}`), {
            gems: FieldValue.increment(out.reward),
            updated_at: FieldValue.serverTimestamp(),
          });
          tx.set(paidRef, {
            uid: inviter,
            kind: "referral",
            gems: out.reward,
            invitee,
            at: FieldValue.serverTimestamp(),
          });
        });
        out.counted.push({ ...row, paid: out.reward });
      } catch (e) {
        out.errors.push({ invitee, why: e.message });
      }
    }
    return out;
  } finally {
    await app.delete();
  }
}

if (import.meta.url === `file://${process.argv[1]}`) {
  const argv = process.argv.slice(2);
  const flag = (n) => {
    const i = argv.indexOf(n);
    return i >= 0 && argv[i + 1] ? argv[i + 1] : "";
  };
  try {
    const out = await countReferrals({ commit: argv.includes("--commit"), only: flag("--inviter") });
    console.log(`referrals for ${out.day} (reward ${out.reward} gems)${out.commit ? "" : " - dry run, nothing written"}`);
    console.log(`counted ${out.counted.length}, waiting ${out.waiting.length}, already paid ${out.alreadyPaid.length}, errors ${out.errors.length}`);
    for (const r of out.counted) {
      console.log(`  ${out.commit ? "PAID" : "would pay"} ${out.reward} to ${r.inviter} for ${r.name || r.invitee}`);
    }
    for (const r of out.waiting) console.log(`  waiting  ${r.name || r.invitee}: ${r.why}`);
    for (const r of out.errors) console.log(`  error    ${r.invitee}: ${r.why}`);
    process.exit(0);
  } catch (e) {
    console.error(`referrals refused: ${e.message}`);
    process.exit(1);
  }
}
