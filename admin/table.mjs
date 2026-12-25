// The prize table check, on its own so it can be tested without a database or a
// key. A table that does not add up to the pool pays the wrong money: short, and
// the announcement is a lie; long, and he pays out more than he budgeted. Either
// way the settlement refuses to run.

export function checkTable(table, pool) {
  if (!Array.isArray(table) || table.length === 0) {
    return { ok: false, why: "prize_table is missing or empty" };
  }
  for (const v of table) {
    if (typeof v !== "number" || !Number.isFinite(v) || v < 0) {
      return { ok: false, why: `prize_table holds a value that is not a number: ${JSON.stringify(v)}` };
    }
  }
  for (let i = 1; i < table.length; i++) {
    if (table[i] > table[i - 1]) {
      return { ok: false, why: `rank ${i + 1} pays more than rank ${i}, the table must not increase` };
    }
  }
  const sum = table.reduce((a, b) => a + b, 0);
  if (Math.round(sum) !== Math.round(Number(pool || 0))) {
    return { ok: false, why: `prize_table sums to ${sum}, prize_pool is ${pool}` };
  }
  return { ok: true, sum };
}
