// The counting rule, checked without a database.
import assert from "node:assert";
import { tasksDone, dayKey, REQUIRED_TASKS } from "./referrals.mjs";

let pass = 0;
const ok = (n, f) => { f(); pass++; console.log(`ok   ${n}`); };
const day = "2026-12-18";

ok("today, every required task done, no invite: counts", () =>
  assert.strictEqual(tasksDone(JSON.stringify({ task_day: day, task_done: { ads: true, online: true, whatsapp: true } }), day).done, true));
ok("one task missing: does not count", () =>
  assert.strictEqual(tasksDone(JSON.stringify({ task_day: day, task_done: { ads: true, online: true } }), day).done, false));
ok("a task from yesterday does not count", () =>
  assert.strictEqual(tasksDone(JSON.stringify({ task_day: "2026-12-17", task_done: { ads: true, online: true, whatsapp: true } }), day).done, false));
ok("the invite task alone is not enough", () =>
  assert.strictEqual(tasksDone(JSON.stringify({ task_day: day, task_done: { invite: true } }), day).done, false));
ok("broken progress does not count", () => assert.strictEqual(tasksDone("not json", day).done, false));
ok("empty progress does not count", () => assert.strictEqual(tasksDone("", day).done, false));
ok("the invite task is never in the required list", () => assert.ok(!REQUIRED_TASKS.includes("invite")));
ok("the day key is a plain date", () => assert.match(dayKey(new Date("2026-12-18T22:30:00Z")), /^\d{4}-\d{2}-\d{2}$/));
ok("the day key rolls at Cairo midnight", () =>
  assert.strictEqual(dayKey(new Date("2026-12-18T21:30:00Z")), "2026-12-18") &&
  assert.strictEqual(dayKey(new Date("2026-12-18T22:30:00Z")), "2026-12-19"));
console.log(`\n${pass} checks passed`);
