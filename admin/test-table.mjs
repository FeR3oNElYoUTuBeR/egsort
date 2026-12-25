// checks the real table in config/firestore_app.json against the pool, plus the
// cases that must be refused. No key, no network, no database.
import fs from "node:fs";
import { checkTable } from "./table.mjs";

const cfg = JSON.parse(fs.readFileSync(new URL("../config/firestore_app.json", import.meta.url), "utf8"));
let fails = 0;
function expect(label, got, want) {
  const ok = got.ok === want;
  if (!ok) fails++;
  console.log(`${ok ? "ok  " : "FAIL"} ${label}: ${got.ok ? `sum ${got.sum}` : got.why}`);
}

expect("his real table against its pool", checkTable(cfg.prize_table, cfg.prize_pool), true);
expect("a table one short", checkTable(cfg.prize_table.map((v, i) => (i === 0 ? v - 1 : v)), cfg.prize_pool), false);
expect("a table one long", checkTable(cfg.prize_table.map((v, i) => (i === 0 ? v + 1 : v)), cfg.prize_pool), false);
expect("empty table", checkTable([], 10000), false);
expect("a table that rises", checkTable([1000, 1000, 1001], 3001), false);
expect("a value that is not a number", checkTable([1000, "500"], 1500), false);
expect("pool missing", checkTable(cfg.prize_table, 0), false);
console.log(fails === 0 ? "\nall checks passed" : `\n${fails} check(s) failed`);
process.exit(fails === 0 ? 0 : 1);
