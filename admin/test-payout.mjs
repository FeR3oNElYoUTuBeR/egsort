// The two rules that guard a payout, checked without a database or a key.
import assert from "node:assert";
import { requireReceipt, egpOf } from "./payout-rules.mjs";

let pass = 0;
const ok = (name, fn) => {
  fn();
  pass++;
  console.log(`ok   ${name}`);
};

// ---- the receipt: no reference, no payment
ok("a receipt is required", () => assert.throws(() => requireReceipt(undefined), /no receipt/));
ok("an empty receipt is not a receipt", () => assert.throws(() => requireReceipt("   "), /no receipt/));
ok("a three character receipt is refused", () => assert.throws(() => requireReceipt("123"), /not a reference/));
ok("punctuation only is refused", () => assert.throws(() => requireReceipt("...."), /punctuation/));
ok("a real reference passes and is trimmed", () => assert.strictEqual(requireReceipt("  VF-8874123  "), "VF-8874123"));
ok("an Arabic reference passes", () => assert.strictEqual(requireReceipt("فودافون 5521"), "فودافون 5521"));

// ---- the peg: what he actually sends
ok("6000 gems is 3 EGP", () => assert.strictEqual(egpOf("gems", 6000), 3));
ok("12000 gems is 6 EGP", () => assert.strictEqual(egpOf("gems", 12000), 6));
ok("5000 coins is 5 EGP", () => assert.strictEqual(egpOf("coins", 5000), 5));
ok("250 coins is 0.25 EGP", () => assert.strictEqual(egpOf("coins", 250), 0.25));
ok("an unknown kind is refused", () => assert.throws(() => egpOf("gold", 10), /unknown kind/));

console.log(`\n${pass} checks passed`);
