// The two rules a payout has to obey, kept apart from the database code so they
// can be checked without a key: the peg, and the receipt.

export const PEG = { gems: 2000, coins: 1000 }; // units to the Egyptian pound
export const MIN_RECEIPT = 4; // anything shorter is a typo, not a reference

// the receipt is the whole point of the record: refuse anything that is not a
// reference a person could look up in his own statement
export function requireReceipt(raw) {
  const s = String(raw ?? "").trim();
  if (s === "") throw new Error("refusing to mark a claim paid with no receipt reference (--receipt)");
  if (s.length < MIN_RECEIPT) throw new Error(`refusing a receipt of ${s.length} characters: that is not a reference`);
  if (!/[0-9]/.test(s) && !/[A-Za-z\u0600-\u06FF]/.test(s)) {
    throw new Error("refusing a receipt made only of punctuation");
  }
  return s;
}

export function egpOf(kind, amount) {
  const peg = PEG[kind];
  if (!peg) throw new Error(`unknown kind ${kind}`);
  return Math.round((Number(amount) / peg) * 100) / 100;
}
