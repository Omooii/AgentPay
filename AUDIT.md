# AgentPay — Security Audit

**Audit:** AI-assisted self-audit in a separate review session from the build; line-by-line review + threat model + Foundry PoCs. This was not an independent third-party audit.
**Current status (3 Dec 2026):** the fixed contract is live at
`0x8415ef3c57c6f7aafd083555ef683f010e6e3c38`; see the post-audit redeploy
update at the end of §7. Historical sections below describe the pre-fix
deployment at audit time.
**Date:** 2 Dec 2026
**Target:** `src/AgentPay.sol` (single contract, ~300 lines), `agent/*.mjs`, tests
**Live deployment:** Aevum testnet (chain 44005), AgentPay
`0x49C1205aEcDe88d2Cd0122e67C7681711776BC6b`, token tUSD8
`0x456569838f1d43009A91ebA4263147Afd7233483`
**Method:** line-by-line review + threat model + Foundry PoCs (local + `--fork-url`
against the real tUSD8). Every finding below has a PoC test or a falsification
attempt. No live state was changed; all fork probes used `deal()` on a local fork.
**Tests:** `test/audit/AuditPoC.t.sol` (17 tests, local) +
`test/audit/AuditFork.t.sol` (3 tests, fork). Full suite after this audit:
**41 passed, 0 failed** (`forge test --fork-url https://rpc-test.qday.info`).

**Post-audit fixes — applied 2 Dec 2026 (see §7):** A-01 (`ZeroMerchant`) and
A-04 (`ZeroAmount`) fixed in `src/AgentPay.sol`; A-09 (`sessionId` in
`InvoicePaid`); A-07 off-chain verification in `agent/demo.mjs`; A-08 doc
fixes + threat-model docs. The A-01/A-04 PoCs were converted into regression
tests and a new A-09 event test was added. Full suite after fixes: **42
passed, 0 failed** (fork). **Note:** the repo code is now the FIXED version —
it is no longer byte-identical to the live deployment (which is the pre-fix
bytecode). Redeploy is pending the owner's decision; no live transaction was
sent during the fixes.

## 0. Deployment identity at audit time — audited code matched the live code

> Historical note: this section describes the pre-fix code audited earlier on
> 2 Dec 2026. After the §7 fixes, the repo code is no longer byte-identical to
> the live deployment. The live contract remains pre-fix until redeploy.

- At audit time, live runtime bytecode (4,809 bytes, fetched via `eth_getCode`) is identical to
  the locally compiled artifact except for exactly **two 20-byte regions, both
  containing the tUSD8 address** — the immutable `token` slots filled at deploy
  time. The metadata hash was identical. At that point, the live contract was
  byte-for-byte the then-current source in this repo.
- Live state matches the demo record: `sessionCounter > 0`, session #2 revoked,
  `spent == 3,500,000` (verified by a fork read of the live contract).
- tUSD8 (probed live): 1,496 bytes of code, **not** an EIP-1967 proxy,
  `paused()` returns `false`. Fork tests prove: `transferFrom` returns `bool`,
  moves the **exact** amount (no fee), and **reverts on transfers to
  address(0)**. That last property matters for finding A-01.

## 1. Threat model

| Actor | Power | Bounded by |
|---|---|---|
| Payer | Creates/revokes own sessions, sets allowance | Own funds only |
| Agent (session key) | Calls `payInvoice` for its session | Session caps, expiry, merchant restriction, valid merchant signatures |
| Merchant | Signs invoices for its own address | Can only be paid what it signed; cannot touch other merchants' invoices |
| Outsider | Sees all signatures/invoices on-chain | Cannot call `payInvoice` (agent-only); cannot forge signatures |
| Compromised agent key | Pays any merchant-signed invoice in its sessions; can self-deal in any-merchant sessions (A-02) | Session caps; needs a valid merchant signature (or self-signs as merchant in any-merchant sessions) |
| Compromised merchant key | Signs arbitrary invoices for that merchant | Session caps for that merchant; payer can revoke |
| Malicious token | Reverts / misbehaves inside `transferFrom` | Payment fails safely (whole tx reverts); cannot move funds or corrupt accounting (F-07/F-08) |

Design invariants verified: (1) no payment without a valid merchant signature for
the exact amount; (2) no payment outside session caps/expiry/revocation;
(3) no payment twice for the same invoiceId — globally, across sessions;
(4) the agent never holds funds or the payer's key.

## 2. Findings

| ID | Severity | Title | PoC |
|---|---|---|---|
| A-01 | **Low** | Zero-address merchant signature bypass — `ecrecover` failure returns `address(0)`, which equals a zero merchant — **FIXED 2 Dec 2026** | `testAudit_A01_ZeroAddressMerchantBypassReverts` (regression) |
| A-02 | **Low** | Any-merchant session lets a compromised agent self-deal up to the caps | `testAudit_A02_AgentSelfDealsInAnyMerchantSession` |
| A-03 | **Low** | Revoke front-running window — a payment mined before the revoke still succeeds | `testAudit_A03_RevokeOrderingWindow` |
| A-04 | **Info** | Zero-amount invoice is payable and marks the invoiceId paid — **FIXED 2 Dec 2026** | `testAudit_A04_ZeroAmountInvoiceReverts` (regression) |
| A-05 | **Info** | Fee-on-transfer token breaks the receipt (merchant short, `spent` full) | `testAudit_A05_FeeTokenAccountingGap` |
| A-06 | **Info** | Non-bool-returning (USDT-style) token breaks every `payInvoice` | `testAudit_A06_NoReturnTokenBreaksPay` |
| A-07 | **Info** | Agent script did not verify signature/expiry/payer/merchant off-chain — bad invoices burn agent gas (~42,457 gas each) — **FIXED 2 Dec 2026** | `testAudit_A04_BadInvoiceCostsAgentGas` |
| A-08 | **Info** | Docs said payments are queryable via `paymentOf`, the contract has `getPayment` — **FIXED 2 Dec 2026** | historical grep finding |
| A-09 | **Info** | `InvoicePaid` event had no `sessionId` — receipts could not be tied to a session from the event alone — **FIXED 2 Dec 2026** | regression test |
| A-10 | **Info** | No global pause — incident response is per-payer revoke only | static (no owner/admin) |
| A-11 | **Info** | Allowance should be the exact sum of active session caps, never infinite | static (demo already does exact) |
| A-12 | **Info** | `deploy.mjs` does not verify the token address has code before deploying | static |
| A-13 | **Info** | Agent key is ephemeral per demo run — losing it orphans the session (funds stay safe; payer must revoke + recreate) | static (live demo session #1) |

**Counts: 0 Critical, 0 High, 3 Low, 10 Informational.**

### A-01 [Low] Zero-address merchant signature bypass

`_recoverSigner` returns `address(0)` for any invalid signature (wrong length,
bad `v`, high `s`, or `ecrecover` returning zero for `r = 0` / `s = 0`).
`payInvoice` then checks `_recoverSigner(inv, signature) != inv.merchant`.
If `inv.merchant == address(0)`, an attacker can pass a garbage 65-byte
signature (`r = 0, s = 0, v = 27`) and the check passes — **no merchant ever
signed anything**. In an any-merchant session the payment then executes and
`transferFrom(payer, address(0), amount)` burns the payer's funds.

- **PoC:** `testAudit_A01_ZeroAddressMerchantBypass` — passes; payer loses
  1,000,000, `address(0)` gains 1,000,000, payment recorded as paid.
- **Scope:** only any-merchant sessions. Merchant-restricted sessions are
  protected by the `MerchantNotAllowed` check (proven by
  `testAudit_A01_BlockedWhenMerchantRestricted`).
- **Live impact: NIL for this deployment.** Fork probe
  (`testFork_ZeroAddressMerchantOnRealToken`,
  `testFork_ZeroAddressTransferDirect`) proves the real tUSD8 **reverts**
  transfers to `address(0)`, so the bypass reverts on-chain today. The hole
  is real at the contract level and would burn funds against any token that
  allows zero-address transfers. Do not rely on token behavior for this.
- **Fix (must-fix, 2 lines) — APPLIED 2 Dec 2026:**
  ```solidity
  error ZeroMerchant();
  // in payInvoice, after the payer check:
  if (inv.merchant == address(0)) revert ZeroMerchant();
  ```
  Regression test `testAudit_A01_ZeroAddressMerchantBypassReverts` now asserts
  the bypass reverts `ZeroMerchant` (the old PoC proved the burn pre-fix).
  The companion test `testAudit_A01_BlockedWhenMerchantRestricted` was updated
  to expect `ZeroMerchant` (the guard runs before `MerchantNotAllowed`).
  Belt-and-braces alternative: also reject a zero signer in `_recoverSigner`
  (`if (signer == address(0)) return address(0);` is already implied — the
  explicit merchant check is the correct layer).

### A-02 [Low] Any-merchant session lets a compromised agent self-deal

In an any-merchant session (`merchant == address(0)`), the agent can sign an
invoice naming **itself** as merchant (the agent key signs the EIP-712 quote)
and pay it. No merchant key is needed. The payment is "valid" by every
contract check.

- **PoC:** `testAudit_A02_AgentSelfDealsInAnyMerchantSession` — passes; the
  agent receives 1,000,000. Blocked in restricted sessions
  (`testAudit_A02_SelfDealBlockedWhenRestricted`).
- **Impact:** bounded by the session caps, and a compromised agent key is
  already inside the trust boundary — but the self-dealing angle is not stated
  in the docs, and it means an any-merchant session's worst case is "agent
  steals up to the caps", not just "agent pays a wrong merchant".
- **Fix (process, not code):** prefer merchant-restricted sessions; treat
  any-merchant sessions as higher-trust; keep caps small and expiries short.
  Document this in the README threat model.

### A-03 [Low] Revoke front-running window

Revocation is a separate transaction. A `payInvoice` that is mined **before**
the `revokeSession` transaction — same block, earlier index, or simply
broadcast first — succeeds even if the payer broadcast the revoke first.
There is no on-chain way to cancel an in-flight payment.

- **PoC:** `testAudit_A03_RevokeOrderingWindow` — payment mined before the
  revoke succeeds; payment after the revoke reverts `SessionIsRevoked`.
- **Impact:** small. Caps bound the loss, and the agent could already have
  spent up to the caps before the payer noticed. The marginal risk is one
  extra in-flight payment.
- **Fix:** none practical at this scope (would need a commit/reveal or
  timelock, which is out of scope for the challenge). Document the window.

### A-04 [Info] Zero-amount invoice marks paid

A merchant-signed invoice with `amount == 0` pays successfully, moves no
funds, and permanently marks the invoiceId paid.

- **PoC:** `testAudit_A04_ZeroAmountInvoiceMarksPaid`.
- **Fix (1 line, do with A-01) — APPLIED 2 Dec 2026:**
  `if (inv.amount == 0) revert ZeroAmount();` Regression test
  `testAudit_A04_ZeroAmountInvoiceReverts` asserts the revert.

### A-05 [Info] Fee-on-transfer token breaks the receipt

With a 1%-fee token, a 2,500,000 invoice delivers 2,475,000 to the merchant
while `spent` and the `Payment` record claim 2,500,000.

- **PoC:** `testAudit_A05_FeeTokenAccountingGap`.
- **Status:** not applicable to tUSD8 — the fork test proves exact transfer.
  Document the assumption: "AgentPay assumes a standard ERC-20 with exact
  transfer amounts; fee-on-transfer / rebasing tokens are unsupported."

### A-06 [Info] Non-bool-returning token breaks every payment

A USDT-style token whose `transferFrom` returns no data makes `payInvoice`
revert at the ABI decode (the interface declares `returns (bool)`), even
though the transfer itself would succeed.

- **PoC:** `testAudit_A06_NoReturnTokenBreaksPay`.
- **Status:** not applicable to tUSD8 (returns `bool`, fork-proven). Re-check
  on any redeploy against a different token.

### A-07 [Info] Agent does not verify off-chain before submitting

`agentPays` in `agent/demo.mjs` checks session agent, revocation, expiry and
caps, and whether the invoice was paid — but it does **not** verify the
merchant's EIP-712 signature, the invoice expiry, `inv.payer`, or the merchant
allowlist. The contract re-checks everything, so this is not a fund risk; it
is a gas-griefing vector (a malicious merchant can feed the agent invalid
invoices and the agent burns gas on reverts) and worse error reporting.

- **PoC:** `testAudit_A04_BadInvoiceCostsAgentGas` — one reverted
  `payInvoice` burns **42,457 gas**.
- **Fix — APPLIED 2 Dec 2026:** in `agentPays`, verify the signature (viem
  `verifyTypedData`), invoice expiry, payer match and merchant allowlist
  before submitting (plus zero-merchant / zero-amount / invoiceId checks).
  Validated by two local anvil dry-runs (default 2.50 + 1.00 and small
  1.00 + 0.50 invoices) — both passed end-to-end through the new checks.

### A-08 – A-13 [Info]

- **A-08** — README.md:50 and CONCEPT.md:42 say receipts are "queryable via
  `paymentOf(invoiceId)`"; the contract exposes `getPayment`. Fix the docs.
  **FIXED 2 Dec 2026** — both docs now say `getPayment(invoiceId)`.
- **A-09** — `InvoicePaid` has no `sessionId`. Add it for auditability:
  `event InvoicePaid(bytes32 indexed invoiceId, uint256 indexed sessionId, ...)`.
  (Changing the event changes the bytecode — do it in the same redeploy as A-01
  if the team wants it; otherwise leave it.) **FIXED 2 Dec 2026** —
  `sessionId` added as an indexed topic (merchant is now non-indexed, staying
  within the 3-indexed-topic limit); regression test
  `testAudit_A09_InvoicePaidCarriesSessionId` asserts the emitted topics/data.
  The demo script does not decode the event — verified by grep, nothing broke.
- **A-10** — No owner/admin/pause by design. Incident response is each payer
  revoking their own session. Document this tradeoff.
- **A-11** — Allowance is per (payer, AgentPay), not per session. The demo
  already approves exactly the session cap (good). Document: approve the exact
  sum of active session caps, never infinite.
- **A-12** — `deploy.mjs` should `eth_getCode` the token address before
  deploying (a typo'd token address bricks the deployment).
- **A-13** — The agent key is generated fresh per demo run and not persisted
  (live demo session #1's agent key was lost and the session had to be
  revoked). Funds are never at risk — the payer revokes and recreates — but
  document key management for any production use.

## 3. Falsified threats — defenses that hold (each with a passing PoC)

| Threat | PoC | Result |
|---|---|---|
| Malleable (high-s) signature accepted | `testAudit_F01_HighSSignatureRejected` | Rejected (`BadSignature`) — low-s rule works |
| Non-standard `v` (31) accepted | `testAudit_F02_WrongVRejected` | Rejected |
| Signature replayed on another chain | `testAudit_F03_CrossChainSignatureRejected` | Rejected — domain binds `chainId` + `verifyingContract` |
| Same invoice paid in two sessions | `testAudit_F04_SameInvoiceAcrossSessions` | Second reverts `AlreadyPaid` — registry is global |
| Expiry off-by-one | `testAudit_F05/F06_*Boundary` | Pay at exactly `expiresAt` succeeds; at `+1s` reverts |
| Re-entrancy (same invoice) | `testAudit_F07_ReentrancySameInvoiceFails` | Re-entrant call fails at the agent check; nothing moves |
| Re-entrancy (different invoice) | `testAudit_F08_ReentrancyDifferentInvoiceFails` | Same — agent-only check + CEI + caps hold |
| Double-pay / over-cap / tampered amount / wrong signer / wrong agent / wrong merchant / revoked / expired | existing `test/AgentPay.t.sol` (19 tests) + live demo | All revert with the expected errors |
| Integer overflow in cap accounting | Solidity 0.8 checked math; `spent + amount` reverts on overflow | No finding |
| `block.timestamp` manipulation | Forge linter flags 3 uses; expiries are days-long, validator shift is seconds | Negligible |
| `transferFrom` with arbitrary `from` | Forge linter `arbitrary-send-erc20` | Intentional by design: pull from the session payer via allowance, guarded by all session checks |

Notes on the two re-entrancy PoCs: a re-entrant call from inside `transferFrom`
has `msg.sender == token`, never the session agent, so it fails at the
`NotSessionAgent` check before reaching any state. Combined with
checks-effects-interactions ordering (`spent` and `payments` are committed
before the external call) and the cap accounting, re-entrancy cannot move funds
or corrupt accounting. Worst case is a revert (DoS), which requires a malicious
token — tUSD8 is not one.

## 4. What this audit did NOT cover

- The Aevum chain / RPC / explorer themselves (trusted infrastructure).
- The dashboard `index.html` (read-only UI; no funds flow through it).
- The video / submission text (not code).
- Formal verification / fuzzing beyond the 41 tests available at audit time
  (42 after post-audit fixes; a fuzz pass over
  `payInvoice` with random invoices/sessions is a reasonable follow-up, not a
  blocker).

## 5. Verdict — FIX FIRST, then submit

**The contract is fundamentally sound, but do not submit it as-is: fix A-01
(and A-04 in the same change) first.** A-01 is a genuine signature-verification
hole — it happens to be neutralised on this deployment only because the real
tUSD8 reverts zero-address transfers. A sharp judge or auditor will find it,
and "the token saved us" is not a defence of the contract. The fix was two
lines; A-04 was one more line. Both fixes are now in repo code, but the live
deployment remains pre-fix until redeploy.

**Required before submission:**
1. ~~Apply the A-01 fix (`ZeroMerchant`) + A-04 fix (`ZeroAmount`) to
   `src/AgentPay.sol`.~~ **DONE 2 Dec 2026** (plus A-09 `sessionId` event).
2. ~~Re-run the full suite: `forge test --fork-url https://rpc-test.qday.info`
   (must stay 41+ passed, including the new audit tests — A-01's PoC must then
   FAIL, i.e. the bypass no longer works; update that test to assert the
   revert).~~ **DONE 2 Dec 2026 — 42 passed, 0 failed** (fork). The A-01 PoC
   was converted to `testAudit_A01_ZeroAddressMerchantBypassReverts` and the
   A-04 PoC to `testAudit_A04_ZeroAmountInvoiceReverts`; new A-09 event test
   added. See §7 for the full validation record.
3. Redeploy + re-demo live. **Budget warning:** remaining faucet funds are
   **0.898 tQDAY / 1.50 tUSD8** (one-shot faucet, no second claim). Redeploy
   costs ~0.001 tQDAY (cheap). A full re-demo needs 3.50 tUSD8, which is **no
   longer affordable** — re-demo with reduced invoices (e.g. 1.00 + 0.50 =
   1.50 tUSD8 exactly, zero margin) or validate the fix on the fork and keep
   the original live demo as the evidence, noting the redeploy in the README.
   Do **not** spend the last tUSD8 without deciding this first.
   **STATUS 2 Dec 2026: PENDING the owner's decision — no live transaction
   was sent during the fixes.** The demo script now accepts
   `DEMO_INV1`/`DEMO_INV2` (decimal tUSD8) so the 1.00 + 0.50 re-demo needs no
   code change; the small-amount path was proven on a local anvil dry-run.
4. ~~Apply the doc fixes (A-08, A-02/A-10/A-11 documentation) and the
   `agentPays` off-chain verification (A-07).~~ **DONE 2 Dec 2026** — A-08
   fixed in README/CONCEPT, threat-model section added to the README (A-02,
   A-03, A-10, A-11, A-05/A-06, A-13), `agentPays` verifies signature/expiry/
   payer/merchant off-chain.

A-02 and A-03 are design properties to document, not code defects. Everything
else is Informational. After steps 1–3 the contract is safe to submit.

## 6. How to run the audit tests

```bash
cd ~/workspace/hackathons/aevum
export PATH="$HOME/.foundry/bin:$PATH"
forge test --match-path test/audit/AuditPoC.t.sol -vv   # 18 local PoCs (was 17; + A-09 event test)
forge test --fork-url https://rpc-test.qday.info --match-path test/audit/AuditFork.t.sol -vvv  # 3 fork probes
forge test --fork-url https://rpc-test.qday.info        # full suite: 42 passed
```

## 7. Post-audit fixes — applied 2 Dec 2026

All fixes below were applied to the repo code. **Nothing was deployed and no
live transaction was sent** — the live deployment (`0x49C1…`) is still the
pre-fix bytecode; redeploy is the owner's decision (see §5 step 3).

### Code — `src/AgentPay.sol`
- A-01: added `error ZeroMerchant();` and, in `payInvoice` right after the
  payer check, `if (inv.merchant == address(0)) revert ZeroMerchant();`
- A-04: added `error ZeroAmount();` and `if (inv.amount == 0) revert ZeroAmount();`
- A-09: `InvoicePaid` now `event InvoicePaid(bytes32 indexed invoiceId,
  uint256 indexed sessionId, address indexed payer, address merchant, address
  agent, uint256 amount)`; emit updated with `sessionId`. (Merchant dropped
  from indexed to stay within the 3-indexed-topic limit; the demo script does
  not decode this event — verified by grep.)

### Tests — `test/audit/AuditPoC.t.sol`, `test/audit/AuditFork.t.sol`
- `testAudit_A01_ZeroAddressMerchantBypass` → renamed
  `testAudit_A01_ZeroAddressMerchantBypassReverts`: same setup, now asserts
  `ZeroMerchant` and that no funds moved. The old passing PoC is preserved
  as a regression test, not deleted.
- `testAudit_A01_BlockedWhenMerchantRestricted`: now expects `ZeroMerchant`
  (the guard runs before `MerchantNotAllowed`).
- `testAudit_A04_ZeroAmountInvoiceMarksPaid` → renamed
  `testAudit_A04_ZeroAmountInvoiceReverts`: asserts `ZeroAmount`.
- New `testAudit_A09_InvoicePaidCarriesSessionId`: records logs of a payment
  and asserts the `InvoicePaid` topics carry `invoiceId`, `sessionId`,
  `payer` and the data carries `merchant`, `agent`, `amount`.
- `AuditFork.t.sol` catch-branch log updated (the revert is now the contract
  guard, not only the token's zero-address block). The fork probe still passes
  either way (try/catch).

### Agent script — `agent/demo.mjs`
- A-07: `agentPays` now verifies off-chain before submitting: merchant EIP-712
  signature (`viem.verifyTypedData`), invoice expiry, payer match, merchant
  allowlist, `invoiceId` recomputation, zero-merchant / zero-amount.
- Invoice amounts parameterizable: `DEMO_INV1` / `DEMO_INV2` (decimal tUSD8,
  defaults `2.50` / `1.00`); the balance guard is now the actual spend
  (`INV1 + INV2`), not the session cap (previously it required ≥10 tUSD8
  while the faucet gives 5.0).

### Docs — `README.md`, `CONCEPT.md`
- A-08: `paymentOf(invoiceId)` → `getPayment(invoiceId)`; event signature
  updated to include `sessionId`; agent-check bullet updated to mention
  off-chain signature verification; demo-flow note on `DEMO_INV1`/`DEMO_INV2`.
- New README threat-model section documenting A-02
  (any-merchant self-deal), A-03 (revoke window), A-10 (no global pause),
  A-11 (exact allowance), A-05/A-06 (standard ERC-20 assumption), A-13
  (throwaway agent key).

### Validation (2 Dec 2026)
- `forge build`: clean (one pre-existing linter note on emit-after-call,
  already justified by audit §3 F-07/F-08).
- `forge test --fork-url https://rpc-test.qday.info`: **42 passed, 0 failed,
  0 skipped** (19 unit + 18 audit PoC + 2 fork + 3 audit fork).
- Targeted: `testAudit_A01_ZeroAddressMerchantBypassReverts`,
  `testAudit_A04_ZeroAmountInvoiceReverts`,
  `testAudit_A09_InvoicePaidCarriesSessionId` — all 3 pass.
- `node --check agent/demo.mjs`: syntax OK; `verifyTypedData` import verified
  as a function in the installed viem.
- Local anvil dry-runs of the fixed demo script (no live funds): defaults
  (2.50 + 1.00, spent 3.50, merchant 3.50, 4 negatives reverted) and small
  amounts (`DEMO_INV1=1.00 DEMO_INV2=0.50`, spent 1.50, merchant 1.50) — both
  full passes through the new off-chain checks. **The live
  `demo-results.json` (chain 44005) was backed up before the dry-runs and
  restored byte-identical afterwards (md5 `384f82c41a2b2dce18f07f421db61254`).**

### Post-audit redeploy update (3 Dec 2026)

The fixed code was redeployed live at
`0x8415ef3c57c6f7aafd083555ef683f010e6e3c38` (deploy tx
`0x6aafe1aacb7f73bfa1f31297788d6b39db5b34194b3eb2807721c435e9852cdd`, block
4725739) and demoed with 0.50 + 0.25 tUSD8 payments. All four negative cases
reverted, the session was revoked, and independent RPC verification confirmed
the payer preserved exactly 0.75 tUSD8. See
`verification-fixed-2026-12-03.json`. Earlier statements in this audit that
redeploy was pending describe the state at audit/fix time on 2 Dec 2026.
