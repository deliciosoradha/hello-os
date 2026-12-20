export class BudgetGuard {
  constructor(private maxSpendUsd: number, private payToAllowlist: Set<string>) {}
  check(amountUsd: number, payTo: string) {
    if (!this.payToAllowlist.has(payTo)) throw new Error("UNTRUSTED_PAY_TO");
    if (amountUsd > this.maxSpendUsd) throw new Error("BUDGET_EXCEEDED");
    return { ok: true, amountUsd, payTo };
  }
}
export const inspect = (resource: string) => ({ resource, rail: "x402", doi: "10.5281/zenodo.25451530" });
