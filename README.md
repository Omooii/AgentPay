# AgentPay — Scoped invoice payments for AI agents on Aevum

**[Aevum Builder Challenge #1](https://dorahacks.io/hackathon/qday/detail)** · Track: Invoice Payments (+ Native AI Assistants) ·
Chain: Aevum testnet (44005) · Token: tUSD8 · Testnet only, no real funds.

> An AI agent receives an invoice, verifies it, and pays it in tUSD8 — inside a
> spending cap the user set, with a key that can only do that, and every payment
> leaving a verifiable on-chain receipt.

**Status (3 Dec 2026): LIVE on Aevum testnet — fixed deployment.** The
post-self-audit AgentPay contract is deployed at
[`0x8415ef3c57c6f7aafd083555ef683f010e6e3c38`](https://explorer-test.qday.info/address/0x8415ef3c57c6f7aafd083555ef683f010e6e3c38)
(deploy tx
[`0x6aafe1aa…52cdd`](https://explorer-test.qday.info/tx/0x6aafe1aacb7f73bfa1f31297788d6b39db5b34194b3eb2807721c435e9852cdd),
block 4725739). The fixed-contract demo ran live on 3 Dec 2026: session #1
created, invoices #1 (0.50 tUSD8) and #2 (0.25 tUSD8) paid, all 4 negative
cases reverted as designed, session revoked — merchant received 0.75 tUSD8 and
the payer preserved exactly 0.75 tUSD8. Every tx hash + explorer link is in
[`demo-results.json`](demo-results.json) and in
[Live deployment](#live-deployment). Contracts written from scratch. The fixed
repo code passes **42/42 tests** in the full Foundry fork suite (19 unit + 18
audit PoC/regression + 2 fork + 3 audit fork).

> **Deployment history — original vs fixed.** The original 2 Dec deployment at
> `0x49c1205aecde88d2cd0122e67c7681711776bc6b` is the pre-fix build and remains
> preserved as evidence in `agentpay.config.pre-fix-2026-12-02.json` and
> `demo-results.pre-fix-2026-12-02.json`. The current deployment above includes
> the AI-assisted self-audit fixes (zero-merchant and zero-amount guards,
> `sessionId` in `InvoicePaid`, stronger off-chain invoice verification).
>
> Remaining task-wallet funds after the fixed demo: **0.75 tUSD8 /
> 0.846316288 tQDAY**. Submission deadline:
> **11 Dec 2026, 15:00 WIB**. Draft tap-concept demo:
> https://youtu.be/uLZhzUZRcF4 (the AI machine/phone tap is a concept
> simulation, not built NFC hardware). The final live demo video has been
> recorded locally from the fixed-contract proof; its YouTube upload is still
> pending. Live dashboard: https://omooii.github.io/AgentPay/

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
  agent, amount)` and is queryable via `getPayment(invoiceId)`. (The current
  fixed deployment emits `InvoicePaid` with `sessionId`; the preserved original
  pre-fix deployment emitted it without that field.)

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

   Invoice amounts default to 2.50 / 1.00 tUSD8 (the original demo) and can be
   overridden without code changes. The fixed-contract demo used
   `DEMO_INV1=0.50 DEMO_INV2=0.25 node agent/demo.mjs`, spending 0.75 total and
   preserving the other 0.75 tUSD8.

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

### Current fixed deployment — 3 Dec 2026

The fixed contract was redeployed and demoed live on Aevum testnet (chain
44005) on 3 Dec 2026, using the remaining faucet funds without a second faucet
claim. It includes the AI-assisted self-audit fixes from commit `d1d9518c`
(zero-merchant / zero-amount guards, `sessionId` in `InvoicePaid`, stronger
off-chain invoice verification).

| Item | Value |
| --- | --- |
| AgentPay (fixed) | [`0x8415ef3c57c6f7aafd083555ef683f010e6e3c38`](https://explorer-test.qday.info/address/0x8415ef3c57c6f7aafd083555ef683f010e6e3c38) |
| Deploy tx | [`0x6aafe1aacb7f73bfa1f31297788d6b39db5b34194b3eb2807721c435e9852cdd`](https://explorer-test.qday.info/tx/0x6aafe1aacb7f73bfa1f31297788d6b39db5b34194b3eb2807721c435e9852cdd) (block 4725739, legacy type 0, gas 1,116,475) |
| tUSD8 | [`0x456569838f1d43009A91ebA4263147Afd7233483`](https://explorer-test.qday.info/address/0x456569838f1d43009A91ebA4263147Afd7233483) |
| Chain | Aevum testnet, 44005 — https://rpc-test.qday.info |
| Explorer | https://explorer-test.qday.info |
| Demo txs | `demo-results.json` and `demo-results.fixed-2026-12-03.json` |
| Independent verification | `verification-fixed-2026-12-03.json` |

Fixed-contract demo transactions (session #1, cap 10.00 / max 5.00 tUSD8,
merchant-only, 7 days; invoices deliberately limited to 0.50 + 0.25 tUSD8):

| Step | Tx hash |
| --- | --- |
| Fund agent (0.05 tQDAY gas) | [`0xa5c867de…db7e`](https://explorer-test.qday.info/tx/0xa5c867de2d2823119a216792e3b4a89b37582beee022e8eaa0bf15981d94db7e) |
| Create session #1 | [`0xd6e0471e…9204`](https://explorer-test.qday.info/tx/0xd6e0471eed9c89e66e9ba96af8b96a421af1f025beb8e7a665af246a92b09204) |
| Approve AgentPay (10.00 tUSD8) | [`0x44fa7ac8…fc21`](https://explorer-test.qday.info/tx/0x44fa7ac89d9bca5117be1cc6b7addc02f50ac0973f47e02bc5aab77c6abbfc21) |
| Invoice #1 paid (0.50 tUSD8) | [`0x6b141c01…da62b`](https://explorer-test.qday.info/tx/0x6b141c015a1db47943eeb7a24182577d0856209af12476c62102bb48f58da62b) |
| Invoice #2 paid (0.25 tUSD8) | [`0x42f77829…d129`](https://explorer-test.qday.info/tx/0x42f77829221512ab3bfc0aaff893ce0f32b5e56cad067cc5c8ba418e4fa6d129) |
| Revoke session #1 | [`0x7a176179…000f`](https://explorer-test.qday.info/tx/0x7a17617949cb173063b0cae66a5d27d8356217db7582412dfd2631391a0f000f) |

Final fixed-demo state (independently verified by direct RPC reads): payer
tUSD8 0.75, payer tQDAY 0.846316288, merchant tUSD8 0.75, session #1 spent
0.75 / 10.00 and revoked. All 4 negative cases reverted (`AlreadyPaid`,
`ExceedsPerPaymentCap`, `BadSignature`, `SessionIsRevoked`).

### Original pre-fix deployment — 2 Dec 2026

Deployed and demoed live on Aevum testnet (chain 44005) on 2 Dec 2026.
**This is the preserved pre-fix deployment** — it predates the AI-assisted
self-audit fixes in commit `d1d9518c`. Its config and results are preserved in
`agentpay.config.pre-fix-2026-12-02.json` and
`demo-results.pre-fix-2026-12-02.json`.
Faucet: 1.0 tQDAY + 5.0 tUSD8 from the QDay Discord faucet (the web faucet
cannot pay the task wallet — see [Faucet](#faucet)).

| Item | Value |
| --- | --- |
| AgentPay | [`0x49c1205aecde88d2cd0122e67c7681711776bc6b`](https://explorer-test.qday.info/address/0x49c1205aecde88d2cd0122e67c7681711776bc6b) |
| Deploy tx | [`0x9ec014ce119f245527554f20dd1c1beb4a69463fa473757969ed9427e5b79061`](https://explorer-test.qday.info/tx/0x9ec014ce119f245527554f20dd1c1beb4a69463fa473757969ed9427e5b79061) (block 4646863, legacy type 0, gas 1,095,929) |
| tUSD8 | [`0x456569838f1d43009A91ebA4263147Afd7233483`](https://explorer-test.qday.info/address/0x456569838f1d43009A91ebA4263147Afd7233483) |
| Chain | Aevum testnet, 44005 — https://rpc-test.qday.info |
| Explorer | https://explorer-test.qday.info |
| Demo txs | `demo-results.pre-fix-2026-12-02.json` (original live run, 2 Dec 2026) |

Live demo transactions (session #2, cap 10.00 / max 5.00 tUSD8, merchant-only, 7 days):

| Step | Tx hash |
| --- | --- |
| Fund agent (0.05 tQDAY gas) | [`0x7b6ddaaf…f8ffe`](https://explorer-test.qday.info/tx/0x7b6ddaafcfff9afb0f0a66d067ee379bf0b4a11ea9b7d21efaa77c998b0f8ffe) |
| Create session #2 | [`0xa3be7026…006a79`](https://explorer-test.qday.info/tx/0xa3be702620907a039c79c41ea6004d57424f503a352eeeb265692b8246006a79) |
| Approve AgentPay (10.00 tUSD8) | [`0x1621245b…0ca753`](https://explorer-test.qday.info/tx/0x1621245b90a62dafd8319c9bb77be99ab85ff9316fae7a82157057f94b0ca753) |
| Invoice #1 paid (2.50 tUSD8) | [`0xe7d6a7f7…4e166d`](https://explorer-test.qday.info/tx/0xe7d6a7f7ab8d10c4ffc8519382c1e501e534180f25d89c7950574a5d9a4e166d) |
| Invoice #2 paid (1.00 tUSD8) | [`0xc15b940d…058368`](https://explorer-test.qday.info/tx/0xc15b940d4f5fa6e5fe3a7552896aee639dcd723acae29638c90555cba5058368) |
| Revoke session #2 | [`0x3b13ee11…3eb418b`](https://explorer-test.qday.info/tx/0x3b13ee11ee8d8b1cb33a5cdd3c75902a771722e40ea49fb3b2a74cb3a3eb418b) |

Final original-demo on-chain state (verified by direct RPC reads at the time):
payer tUSD8 1.50 (5.00 − 3.50), merchant tUSD8 3.50, session #2 spent
3.50 / 10.00 and revoked.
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
in the repo (commit `d1d9518c`) and are live in the current fixed deployment
above; the original pre-fix deployment is preserved separately as evidence.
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
