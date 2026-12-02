# AgentPay — Scoped invoice payments for AI agents on Aevum

**[Aevum Builder Challenge #1](https://dorahacks.io/hackathon/qday/detail)** · Track: Invoice Payments (+ Native AI Assistants) ·
Chain: Aevum testnet (44005) · Token: tUSD8 · Testnet only, no real funds.

> An AI agent receives an invoice, verifies it, and pays it in tUSD8 — inside a
> spending cap the user set, with a key that can only do that, and every payment
> leaving a verifiable on-chain receipt.

**Status (2 Dec 2026): LIVE on Aevum testnet — pre-fix deployment.** AgentPay is deployed at
[`0x49c1205aecde88d2cd0122e67c7681711776bc6b`](https://explorer-test.qday.info/address/0x49c1205aecde88d2cd0122e67c7681711776bc6b)
(deploy tx
[`0x9ec014ce…79061`](https://explorer-test.qday.info/tx/0x9ec014ce119f245527554f20dd1c1beb4a69463fa473757969ed9427e5b79061),
block 4646863) and the full demo ran live on 2 Dec 2026: session #2 created,
invoices #1 (2.50 tUSD8) and #2 (1.00 tUSD8) paid, all 4 negative cases
reverted as designed, session revoked — merchant received 3.50 tUSD8, verified
on-chain. Every tx hash + explorer link is in [`demo-results.json`](demo-results.json)
and in [Live deployment](#live-deployment). Contracts written from scratch. The fixed repo code passes **42/42 tests** in the full Foundry fork suite (19 unit + 18 audit PoC/regression + 2 fork + 3 audit fork).

> **Honesty note — the live contract is the pre-fix build.** The deployment above
> predates the fixes from the AI-assisted self-audit (zero-merchant and
> zero-amount guards, `sessionId` in `InvoicePaid`, stronger off-chain invoice
> verification). The fixed code is in the repo at commit
> [`d1d9518c`](https://github.com/Omooii/AgentPay/commit/d1d9518c2edf456c35e37bcdab680a0cb5120517),
> **not live yet**; redeploying the fixed contract and a final live re-demo are
> still pending (planned after a fresh faucet claim). Until the redeploy,
> anything this README says about the fixes describes the repo code, not the
> live contract.
>
> Remaining faucet funds: **1.50 tUSD8 / 0.898 tQDAY**. Submission deadline:
> **11 Dec 2026, 15:00 WIB**. Draft tap-concept demo:
> https://youtu.be/uLZhzUZRcF4 (the AI machine/phone tap is a concept
> simulation, not built NFC hardware). Live dashboard:
> https://omooii.github.io/AgentPay/

## The problem

1. An agent that pays invoices needs money. Today the choice is binary: hand the
   agent your wallet key (unlimited spend, effectively unrevocable) or pay every
   invoice yourself (no automation at all).
2. The starter kit's `Checkout` has a **documented hole**: anyone can mark any order
   paid with *any* amount — `pay(orderId, 1)` marks an order paid for 0.000001
   tUSD8 and can front-run the real buyer. Shipping on `isPaid` alone is unsafe.

## The solution

One contract, `AgentPay` (`src/AgentPay.sol`):

- **Scoped sessions.** The user calls `createSession(agent, merchant, capTotal,
  capPerPayment, expiresAt)`. One agent, optionally one merchant (`address(0)` =
  any), a total cap, a per-payment cap, and an expiry. `revokeSession` kills it
  instantly; expiry is enforced on-chain.
- **Merchant-signed invoices.** An invoice is an EIP-712 quote binding
  `(invoiceId, merchant, payer, amount, expiresAt, nonce)`, with
  `invoiceId = keccak256(merchant, payer, amount, expiresAt, nonce)`. No merchant
  transaction is needed, and the id is unguessable and tamper-evident.
- **Agent verifies, then pays.** The agent script verifies the merchant's
  EIP-712 signature, invoice expiry, payer match and merchant allowlist
  off-chain, checks caps and that the invoice is unpaid, then calls
  `payInvoice(sessionId, invoice, signature)`. The contract re-checks
  everything and pulls **exactly** the signed amount from the payer via
  ERC-20 allowance to the merchant.
- **The agent never holds funds or the user's key.** Money stays in the user's
  wallet; the agent's key can only trigger payments inside the session rules, and
  only pays gas for its own calls.
- **Receipts.** Every payment emits `InvoicePaid(invoiceId, sessionId, payer, merchant,
  agent, amount)` and is queryable via `getPayment(invoiceId)`. (The `sessionId`
  field is in the repo code at `d1d9518c`; the live pre-fix deployment emits
  `InvoicePaid` without it — see the honesty note above.)

This fixes the Checkout hole at the root: a payment succeeds only for the exact
signed amount, to the signed merchant, from the session's payer, inside the
session caps — and each invoice can be paid exactly once.

## Architecture

```
User (payer) ──createSession──▶ AgentPay ──allowance──▶ tUSD8
                                   ▲  ▲
Merchant ──EIP-712 quote──────────┘  │
Agent ──verify → payInvoice───────────┘──▶ merchant (exact amount)
```

- `contracts`: `src/AgentPay.sol` (the only contract; no template code).
- `agent/`: Node + viem demo — `deploy.mjs`, `demo.mjs`, `lib.mjs`.
- `index.html`: static dashboard for GitHub Pages; reads
  `agentpay.config.json` + `demo-results.json` and checks the live chain.
- `test/`: 19 unit tests (`AgentPay.t.sol`, mock token), 18 audit
  PoC/regression tests, 2 fork tests against real tUSD8, and 3 audit fork
  probes — 42 tests in the full fork suite.

## Demo flow

`node agent/demo.mjs` runs (live: after `node agent/deploy.mjs`):

1. Payer creates a session: agent = fresh throwaway key, merchant = demo merchant,
   cap 10 tUSD8 total / 5 tUSD8 per payment, merchant-only, 7 days.
2. Payer approves AgentPay for 10 tUSD8.
3. Merchant signs invoice #1 (2.50 tUSD8, "Web hosting — December") → agent
   verifies and pays. Invoice #2 (1.00 tUSD8, "Domain renewal") → agent pays.
4. Negative cases, each proven to revert:
   - double-pay invoice #1 → `AlreadyPaid`
   - invoice of 6.00 tUSD8 over the 5.00 cap → `ExceedsPerPaymentCap`
   - tampered amount (signed 2.50, submitted 2.60) → `BadSignature`
   - pay after the payer revokes the session → `SessionIsRevoked`
5. Final state: session spent 3.50 / 10.00 tUSD8, merchant received 3.50 tUSD8.
   Results (tx hashes, explorer links) land in `demo-results.json`.

   Invoice amounts default to 2.50 / 1.00 tUSD8 and can be overridden without
   code changes: `DEMO_INV1=1.00 DEMO_INV2=0.50 node agent/demo.mjs` (spends
   1.50 total — the size of a re-demo on the remaining faucet funds).

Dry-run the same script locally first: start `anvil --hardfork shanghai --port 8555`,
then `AEVUM_RPC=http://127.0.0.1:8555 node agent/demo.mjs --mock`.

## Run it

```bash
forge install                                              # installs forge-std (lib/ is not committed)
forge build && forge test                                   # local/unit + audit tests
forge test --fork-url https://rpc-test.qday.info            # full suite: 42 tests
cd agent && npm install && cd ..                            # viem + deps for deploy/demo scripts
node agent/deploy.mjs                                       # deploy to Aevum (needs faucet)
node agent/demo.mjs                                         # full live demo
```

Requirements: Foundry, Node 22+. No pnpm needed (`agent/` uses npm + viem).
The payer is the task wallet; its key is read in-process from
`~/workspace/wallets/evm-task/keypair.json` only, never printed or committed.
Never use any other wallet for this project.

## Faucet

- **Web faucet (faucet.qday.info): BLOCKED for our deployer.** It pays 5 tQDAY
  per claim but requires the recipient to hold ~0.0001 ETH or 1 USDT/USDC on
  Ethereum mainnet. Our task wallet holds 0 of each (verified 2 Dec 2026).
- **Discord faucet (the working route):** join the QDay Discord, react ✅ in
  `#verify`, run `/faucet 0x0f9C24dF885e525586dC3290255847F16a467adA` → 1 tQDAY +
  5 tUSD8, once per Discord account and once per address. That is enough for the
  whole build (deploy < 0.01 tQDAY; demo payments total 3.50 tUSD8).
- Never buy test tokens. The faucet is the only source.

## Live deployment

Deployed and demoed live on Aevum testnet (chain 44005) on 2 Dec 2026.
**This is the pre-fix deployment** — it predates the AI-assisted self-audit fixes in commit
`d1d9518c` (zero-merchant / zero-amount guards, `sessionId` in `InvoicePaid`).
Redeploy of the fixed contract is pending, after a fresh faucet claim.
Faucet: 1.0 tQDAY + 5.0 tUSD8 from the QDay Discord faucet (the web faucet
cannot pay the task wallet — see [Faucet](#faucet)). Remaining: 1.50 tUSD8 /
0.898 tQDAY.

| Item | Value |
| --- | --- |
| AgentPay | [`0x49c1205aecde88d2cd0122e67c7681711776bc6b`](https://explorer-test.qday.info/address/0x49c1205aecde88d2cd0122e67c7681711776bc6b) |
| Deploy tx | [`0x9ec014ce119f245527554f20dd1c1beb4a69463fa473757969ed9427e5b79061`](https://explorer-test.qday.info/tx/0x9ec014ce119f245527554f20dd1c1beb4a69463fa473757969ed9427e5b79061) (block 4646863, legacy type 0, gas 1,095,929) |
| tUSD8 | [`0x456569838f1d43009A91ebA4263147Afd7233483`](https://explorer-test.qday.info/address/0x456569838f1d43009A91ebA4263147Afd7233483) |
| Chain | Aevum testnet, 44005 — https://rpc-test.qday.info |
| Explorer | https://explorer-test.qday.info |
| Demo txs | `demo-results.json` (live run, 2 Dec 2026) |

Live demo transactions (session #2, cap 10.00 / max 5.00 tUSD8, merchant-only, 7 days):

| Step | Tx hash |
| --- | --- |
| Fund agent (0.05 tQDAY gas) | [`0x7b6ddaaf…f8ffe`](https://explorer-test.qday.info/tx/0x7b6ddaafcfff9afb0f0a66d067ee379bf0b4a11ea9b7d21efaa77c998b0f8ffe) |
| Create session #2 | [`0xa3be7026…006a79`](https://explorer-test.qday.info/tx/0xa3be702620907a039c79c41ea6004d57424f503a352eeeb265692b8246006a79) |
| Approve AgentPay (10.00 tUSD8) | [`0x1621245b…0ca753`](https://explorer-test.qday.info/tx/0x1621245b90a62dafd8319c9bb77be99ab85ff9316fae7a82157057f94b0ca753) |
| Invoice #1 paid (2.50 tUSD8) | [`0xe7d6a7f7…4e166d`](https://explorer-test.qday.info/tx/0xe7d6a7f7ab8d10c4ffc8519382c1e501e534180f25d89c7950574a5d9a4e166d) |
| Invoice #2 paid (1.00 tUSD8) | [`0xc15b940d…058368`](https://explorer-test.qday.info/tx/0xc15b940d4f5fa6e5fe3a7552896aee639dcd723acae29638c90555cba5058368) |
| Revoke session #2 | [`0x3b13ee11…3eb418b`](https://explorer-test.qday.info/tx/0x3b13ee11ee8d8b1cb33a5cdd3c75902a771722e40ea49fb3b2a74cb3a3eb418b) |

Final on-chain state (verified by direct RPC reads): payer tUSD8 1.50 (5.00 −
3.50), merchant tUSD8 3.50, session #2 spent 3.50 / 10.00 and revoked.
All 4 negative cases reverted on-chain (`AlreadyPaid`,
`ExceedsPerPaymentCap`, `BadSignature`, `SessionIsRevoked`).

Note: the first live demo attempt failed mid-run on a script bug (a
`chainId` scoping error in `demo.mjs`, fixed) after creating session #1
(tx
[`0xb36de6ea…e2e757`](https://explorer-test.qday.info/tx/0xb36de6ea0f779dd87ff6d691ad7276b7e56d57caadb669c525ed6e3cd8e2e757)).
Session #1's agent key was a fresh throwaway that was never saved, so the
session could never be used; it was revoked by the payer (tx
[`0xa2d1f17f…ecc5eba`](https://explorer-test.qday.info/tx/0xa2d1f17f0acf94b68a181bb56814e6dd116239668af89def430b2c787ecc5eba),
spent 0). The successful demo above is session #2.

Note: the AgentPay address is identical to the HSK SignalRegistry address on
HSK mainnet — same deployer wallet, same nonce 0, different chain. Coincidence
of deterministic `CREATE` addressing, not a shared contract.

## Aevum quirks handled

- **Shanghai EVM** — `evm_version = "shanghai"` in `foundry.toml`; no
  `MCOPY`/`TSTORE`/blob opcodes; the fork tests execute the contract under
  Shanghai rules, which is the empirical proof.
- **1,000-block `eth_getLogs` limit** — the dashboard reads events in chunks.
- **No WebSocket RPC** — polling over HTTPS only.
- **Explorer verification not working yet** — addresses + exact commit are shared
  instead (see the submission checklist in `RESEARCH.md`).
- **Legacy (type 0) transactions** — the deploy and demo scripts send legacy
  transactions, like QDay's own faucet.

## Limitations (honest)

- No ERC-4337 / bundler / paymaster: the organizers support none for this
  challenge, so sessions live in our own contract. A relayer-based gasless flow
  is a roadmap item, not half-built.
- The agent is a script, not a hosted service: it runs where the operator runs
  it. The dashboard is read-only.
- The payer must approve AgentPay up to the session cap (standard ERC-20
  allowance). The cap bounds the exposure; revoking the session stops new
  payments, and the allowance can be reset to zero by the payer at any time.
- Demo merchant is a throwaway key; a production merchant would sign quotes
  from its own backend.

## Threat model (AI-assisted self-audit, 2 Dec 2026)

Reviewed line-by-line with Foundry PoCs in a separate review session from the
build (see `AUDIT.md`; not an independent third-party audit): 0 Critical, 0 High,
3 Low, 10 Informational. Fixes A-01/A-04/A-07/A-08/A-09 applied 2 Dec 2026
in the repo (commit `d1d9518c`) — **not yet on the live deployment**, which is
the pre-fix contract; redeploy is pending (see the honesty note above).
See `AUDIT.md` §7 and `PROGRESS.md`. The properties below are design
decisions, documented so nobody mistakes them for oversights:

- **Any-merchant sessions (A-02).** A session with `merchant == address(0)`
  lets a compromised agent key sign invoices naming itself as merchant and pay
  them, up to the caps. Prefer merchant-restricted sessions; keep any-merchant
  sessions small-capped and short-lived.
- **Revoke front-running (A-03).** Revocation blocks only payments mined after
  it. A payment already in flight when the payer revokes can still land. Caps
  bound the loss; there is no commit/reveal or timelock in this version.
- **No global pause (A-10).** There is no owner or admin. Incident response is
  each payer revoking their own session (and resetting their allowance to zero).
- **Allowance (A-11).** Approve exactly the sum of active session caps, never
  an infinite allowance. The demo approves exactly the session cap.
- **Token assumption (A-05/A-06).** AgentPay assumes a standard ERC-20 whose
  `transferFrom` returns `bool` and moves the exact amount. Fee-on-transfer,
  rebasing, and non-bool-returning (USDT-style) tokens are unsupported; tUSD8
  was verified exact and bool-returning on a fork.
- **Agent key (A-13).** The demo agent key is a fresh throwaway per run and is
  not persisted. Losing it orphans the session (funds stay safe); the payer
  revokes and recreates.

## Roadmap

- v1 (this submission): sessions, merchant-signed invoices, demo + dashboard.
- Next: relayer gasless flow (agent signs, relayer submits), multi-invoice batch
  payments, merchant quote registry on-chain, mainnet readiness review.

## Licenses and credit

- This repo is MIT licensed. All code here is written from scratch from the
  public Aevum docs (`aevum-starter-kit.vercel.app/docs`).
- **No starter-kit code is used.** The kit was cloned for reference, but its
  content failed an execution-risk check, the clone was stopped immediately, and
  nothing from it was copied, built, or installed. The `kit/` directory is not
  part of this repo (git-ignored, reference only). The docs themselves are the
  spec this implementation follows.
- Third-party dependencies: `forge-std` (MIT, Foundry), `viem` (MIT).
  See `NOTICE.md`.
- Based on the problem statement and rules of the Aevum Builder Challenge #1
  (DoraHacks, QDay). tUSD8 is a testnet token with no monetary value.
