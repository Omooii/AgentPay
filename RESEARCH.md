# Aevum Builder Challenge #1 — Research (2 Dec 2026)

All facts verified first-hand unless marked otherwise. Primary sources: starter-kit docs
(https://aevum-starter-kit.vercel.app/docs, crawled 2 Dec 2026), web faucet page
(https://faucet.qday.info), DoraHacks page (https://dorahacks.io/hackathon/qday/detail,
live-checked 2 Dec 08:18 WIB by the coordinator), live Aevum RPC
(https://rpc-test.qday.info).

## Challenge

- Aevum Builder Challenge #1, DoraHacks, free, online, solo or teams of 2–4.
- Build one end-to-end stablecoin payment flow with tUSD8 on Aevum testnet.
- Prize $1,500 USDT: 1st $800 / 2nd $500 / 3rd $200.
- Deadline: submissions close **11 Dec 2026 16:00 HKT = 15:00 WIB**. Judging 12–14 Dec.
  Demo Day + winners **15 Dec 14:00 HKT (13:00 WIB)** — top 5 present live 3–5 min on a video call.
- Submission needs: public GitHub repo, Aevum integration evidence (contracts on testnet),
  live demo/prototype, documentation, demo video (top 5 live).
- 669 hackers registered (2 Dec 08:18 WIB); build count is hidden by the organizer
  ("The organizer is reviewing Builds") — do NOT assume low competition.
- Tracks: Invoice Payments; Payroll and Vesting; Crowdfunding; Confirmation of Payee;
  Decentralized Payments; Digital Ownership; Native AI Assistants; Open Innovation.
- Judging (DoraHacks page + kit docs): UX, reliable end-to-end demo with verifiable
  on-chain activity (tx hashes, explorer links), clear README/docs, innovation,
  agentic mechanics (autonomous agents, session keys, spending limits), technical
  quality, real-world utility, safety/trust (least privilege, spend caps, revocation,
  audit trails), reusable open-source code.

## Chain (verified live 2 Dec)

- QDay Aevum Testnet, chain ID **44005** (eth_chainId 0xabe5), block ~4,632,928.
- RPC `https://rpc-test.qday.info` (HTTPS only, no WebSocket) — answers from this VM.
- Explorer `https://explorer-test.qday.info`.
- Gas token tQDAY (18 decimals), gas price **1 gwei** (eth_gasPrice 0x3b9aca00).
  Docs: 1 tQDAY covers hundreds of contract calls; Checkout deploy < 0.01 tQDAY.
- tUSD8 `0x456569838f1d43009A91ebA4263147Afd7233483`, 6 decimals, USDC-style:
  EIP-2612 permit + EIP-3009 signed transfers. EIP-712 domain name "tUSD8", version "2".
- Multicall3 `0xcA11bde05977b3631167028862bE2a173976CA11`.
- **Shanghai EVM** — no MCOPY/TSTORE/TLOAD/blob ops; Cancun bytecode deploys then
  reverts with `invalid opcode`. Keep `evm_version = "shanghai"`.
- **1,000-block `eth_getLogs` limit** — chunk log reads.
- **Explorer contract verification is NOT working yet** — share addresses + exact commit.
- **Legacy (type 0) transactions** — kit scripts/relayer use them, like QDay's faucet.

## Faucet — VERDICT (2 Dec)

- Task wallet 0x0f9C24dF885e525586dC3290255847F16a467adA on Aevum: **tQDAY 0, tUSD8 0**
  (eth_getBalance 0x0, tUSD8 balanceOf 0 — verified live).
- **Web faucet (faucet.qday.info) — BLOCKED for the task wallet.** It pays 5 tQDAY per
  claim (once/24h/address) but requires the recipient to hold ~0.0001 ETH or 1 USDT
  or 1 USDC on Ethereum mainnet. Task wallet mainnet balances verified via
  eth.drpc.org: **ETH 0, USDT 0, USDC 0**. It will answer "address not eligible".
  Do NOT use the main wallet (seed compromised) or the payout wallet to pass this check.
- **Discord faucet — the only working route.** Join QDay Discord, react ✅ in #verify,
  run `/faucet <address>`: gives **1 tQDAY + 5 tUSD8**, once per Discord account and
  once per address, no mainnet check. Needs the owner's Discord (abitatang) — a
  2-minute phone step. **BLOCKER: no testnet deploy possible until this is done.**
- 1 tQDAY + 5 tUSD8 is enough for the whole build (deploy <0.01 tQDAY; demo
  payments of 1–2.5 tUSD8 each).

## Starter kit — EXECUTION-RISK NOTE

- `git clone --recursive https://github.com/qday-io/aevum-starter-kit.git` was started
  and the clone content **failed an execution-risk check**. The clone was stopped
  immediately; **none of the kit's code, scripts, or configs is used, copied, built,
  or installed in this project.** The kit directory (`kit/`) is reference-only and
  git-ignored from the final repo.
- Consequence (positive for judging): everything in this repo is written from scratch
  from the public docs — no template code. The docs themselves are the spec:
  Checkout semantics (pay / payWithAuthorization / authorizationNonce / paymentOf /
  Paid event), the gasless EIP-3009 pattern, and the Shanghai/log-limit rules.
- Documented Checkout flaw (from the docs, "How the checkout works"): **anyone can
  pay any order with any amount** — `pay(orderId, 1)` marks an order paid for
  0.000001 tUSD8 and can front-run the real buyer. The docs advise: never ship on
  `isPaid` alone, compare the amount, key payments by `keccak256(payer, orderId)`
  or have the merchant sign each quote, use unguessable order ids. Our design
  (CONCEPT.md) fixes this at the root: merchant-signed EIP-712 quotes bound to
  (payer, amount, expiry, nonce) + exact-amount enforcement + paid-once guard.
- FAQ confirmed: no officially supported bundler/paymaster; for budgets, limits,
  expiry and revoke, "write them into your own contract". Account abstraction is
  allowed but unsupported — we do NOT use ERC-4337; sessions live in our own contract.

## Toolchain (verified 2 Dec)

- Foundry (`forge`, `cast`, `anvil`) at ~/.foundry/bin — present.
- Node v24.22.1 — present. **pnpm NOT installed**; npm registry WORKS
  (npm view viem → 2.58.8). Agent script uses npm + viem.
- git 2.43.0 — present. GitHub reachable (200 on git-upload-pack).
- Egress proxy token rotates per exec session; VM restarts often — keep builds
  incremental, save to disk after every step.

## Competitor note

- PayWarden (payroll + payslip NFTs) already shipped by another builder for this
  challenge — do NOT copy payroll. Our concept is invoice payments by an agent.
