# AgentPay — Concept (Aevum Builder Challenge #1)

## One line

An AI agent that receives an invoice, verifies it, and pays it in tUSD8 on Aevum —
inside a spending cap the user set, with a key that can only do that, and every
payment leaving a verifiable on-chain receipt.

## Track

Primary: **Invoice Payments**. Secondary: **Native AI Assistants**.

## The problem (real, from the kit's own docs)

1. An agent that pays invoices needs money. Today the choice is binary: give the
   agent your wallet key (unlimited spend, unrevocable in practice) or pay every
   invoice yourself (no automation at all).
2. The starter kit's `Checkout` has a documented hole: anyone can pay any order
   with any amount — `pay(orderId, 1)` marks an order as paid for 0.000001 tUSD8
   and can front-run the real buyer. Shipping on `isPaid` alone is unsafe.

## The solution — AgentPay (one contract, on Aevum testnet)

A user creates a **scoped session** for an agent, on-chain:

- `createSession(agent, merchant, capTotal, capPerPayment, expiresAt)` — the user
  (payer) authorizes one agent, optionally for one merchant (address(0) = any),
  with a total cap, a per-payment cap, and an expiry. Revocable at any time
  (`revokeSession`); expiry is enforced by the contract.
- The merchant issues an invoice as a **signed EIP-712 quote** — no merchant
  transaction needed. The quote binds `invoiceId, merchant, payer, amount,
  expiresAt, nonce`; `invoiceId = keccak256(merchant, payer, amount, expiresAt,
  nonce)`, so it is unguessable and tamper-evident.
- The agent (an off-chain script) verifies the invoice — merchant signature
  (EIP-712), merchant allowed, amount within caps, not expired, payer matches,
  not already paid — then calls `payInvoice(sessionId, invoice, signature)`. The contract
  re-checks everything and pulls exactly `amount` tUSD8 from the payer via
  allowance to the merchant.
- The agent never holds funds and never holds the user's key. The user's money
  stays in the user's wallet; the agent's key can only trigger payments inside
  the session rules, and only pays gas for its own calls.
- Every payment emits `InvoicePaid(invoiceId, sessionId, payer, merchant, agent, amount)`
  and is queryable via `getPayment(invoiceId)` — the receipt.

## What it fixes at the root (not a surface patch)

- Checkout's any-amount hole: payment succeeds only if `amount` equals the signed
  invoice amount exactly, the signature recovers to the merchant, the invoice was
  never paid, and the payer matches the session owner. A `pay(orderId, 1)`-style
  underpayment cannot mark anything paid; a tampered amount breaks the signature.
- Replay: each invoiceId can be paid once; the nonce binds the quote to one invoice.
- Runaway agent: total cap + per-payment cap + expiry + instant revoke. Least
  privilege by construction — the session is the permission, and it is narrow.
- Front-running the authorization: the EIP-712 signature is bound to this contract,
  this chain, this invoice, and this payer; it cannot be replayed elsewhere or
  reused for a different invoice.

## Demo flow (end-to-end, all on Aevum testnet, all verifiable)

1. User (task wallet) creates a session: agent = fresh throwaway key, merchant =
   demo merchant key, capTotal 10 tUSD8, per-payment 5 tUSD8, expiry +7 days.
   User approves AgentPay for 10 tUSD8.
2. Merchant signs invoice #1: 2.5 tUSD8, "Web hosting — December".
3. Agent script fetches the invoice, verifies it (merchant, caps, expiry,
   unpaid), submits `payInvoice`. Receipt: tx hash + explorer link.
4. Agent pays invoice #2: 1.0 tUSD8. Total spent 3.5 / 10.
5. Negative cases, each shown reverting cleanly (the "failures handled" judges ask for):
   - same invoice paid twice → `AlreadyPaid`;
   - invoice of 6 tUSD8 over the 5 tUSD8 per-payment cap → `ExceedsPerPaymentCap`;
   - invoice after the user revokes the session → `SessionIsRevoked`;
   - invoice with a tampered amount (signature no longer matches) → `BadSignature`.
6. Dashboard (static site, GitHub Pages) shows sessions, invoices, receipts and
   explorer links, reading events with 1,000-block chunks.

## Why this concept (and not the alternatives)

- Payroll (PayWarden) is already shipped by another builder for this challenge.
- Crowdfunding / Confirmation of Payee / Digital Ownership are less agentic and
  don't use the session/budget story the judging criteria explicitly reward
  ("scoped sessions, budgets, expiry", "least-privilege sessions, budget caps,
  safe key storage, injection protection, audit trails, verifiable receipts,
  easy revoke" — the kit's own judging table).
- Invoice Payments is the kit's best-documented track (Checkout is an invoice
  primitive), and the agent + session design turns the kit's own documented
  Checkout flaw into the project's root-cause story.

## What is NOT in scope

- No ERC-4337 / bundler / paymaster (unsupported by the organizers for this
  challenge; sessions live in our own contract instead).
- No fiat, no real funds, no mainnet. Testnet only.
- No relayer gasless flow in v1 (the agent pays its own gas; ~1 gwei, trivial).
  The contract is compatible with a future relayer because `payInvoice` is
  callable by the session agent only — a relayer would need the agent's key,
  so gasless is deliberately out of scope rather than half-built.

## Deliverables

- `src/AgentPay.sol` (+ Foundry tests, Shanghai EVM version).
- `agent/` — Node + viem demo script (verify → pay → receipt → negative cases).
- `index.html` — static dashboard (GitHub Pages), reads AgentPay events via RPC.
- `README.md` — architecture, setup, how to run the demo, addresses + tx hashes,
  limitations, roadmap. `NOTICE.md` — third-party licenses (forge-std MIT;
  no kit code is used).
- Demo videos: original live-demo recording plus the draft tap-concept video
  at https://youtu.be/uLZhzUZRcF4. The AI machine/phone tap is a concept
  simulation, not built NFC hardware; final video follows redeploy/re-demo.
- Public repo: https://github.com/Omooii/AgentPay · Dashboard:
  https://omooii.github.io/AgentPay/
- Current status: fixed contract is live at
  `0x8415ef3c57c6f7aafd083555ef683f010e6e3c38`; fixed repo code passes 42/42
  fork tests and the fixed demo paid 0.50 + 0.25 tUSD8. Submission deadline:
  11 Dec 2026, 15:00 WIB.
