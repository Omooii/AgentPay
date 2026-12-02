# AgentPay — Progress log

## 2 Dec 2026 (build day 1)

- Research done from primary sources (starter-kit docs, faucet page, DoraHacks
  live check, live RPC). See RESEARCH.md.
- Concept: AgentPay — scoped sessions + merchant-signed EIP-712 invoices.
  Track: Invoice Payments (+ Native AI Assistants). See CONCEPT.md.
- `src/AgentPay.sol` written from scratch. `forge test`: **19/19 pass** (unit),
  **21/21 pass** with `--fork-url` (incl. 2 fork tests vs real tUSD8).
- Agent script (`agent/`): `deploy.mjs` + `demo.mjs` (Node + viem 2.58.8).
  Full demo dry-run on local anvil (Shanghai): session → 2 payments (2.50 +
  1.00 tUSD8) → 4 negative cases all revert → revoke → final spent 3.50/10.
  Results in `demo-results.json` (chain 31337 — LOCAL, not live).
- Dashboard `index.html` (static, GitHub Pages): shows recorded demo + live
  chain check; handles not-deployed / dry-run / live states.
- README.md, NOTICE.md, LICENSE (MIT) written. No kit code used anywhere
  (kit/ is reference-only, git-ignored — its content failed an execution-risk
  check; clone was stopped immediately).
- **BLOCKER — faucet: CLEARED 2 Dec ~08:39 WIB.** Tatang ran the Discord faucet:
  task wallet now holds **1.0 tQDAY + 5.0 tUSD8** on Aevum (verified live
  on-chain at block 4,646,812, re-verified before deploying).

## Live deploy + demo — DONE 2 Dec 2026 (same morning)

- **Balances re-verified first-hand** (curl vs rpc-test.qday.info): chain 44005,
  block 4,646,845, tQDAY 1.0, tUSD8 5.0, nonce 0.
- **Deploy SUCCEEDED first try** (legacy type-0 accepted — the probe passed):
  AgentPay `0x49c1205aecde88d2cd0122e67c7681711776bc6b`, deploy tx
  `0x9ec014ce…79061`, block 4646863, gas 1,095,929 (~0.0011 tQDAY). Receipt
  status 1, code verified at the address via independent RPC reads.
  (Same address as the HSK SignalRegistry on HSK mainnet — same deployer
  wallet + nonce 0, different chain; deterministic CREATE addressing.)
- **Demo attempt 1 FAILED mid-run** on a script bug: `note()` in demo.mjs
  referenced `chainId`, which was scoped inside `main()` → ReferenceError
  after the create-session tx landed. Root-caused from the log (not retried
  blindly): session #1 was created on-chain (tx `0xb36de6ea…e2e757`, block
  4646896) but its agent/merchant keys were fresh throwaways never saved, so
  the session could never be used. Also fixed a too-strict balance guard
  (`>= 10 tUSD8` → `>= 3.50`, the actual spend; faucet only gives 5.0).
  `chainId` moved to module scope; guard corrected.
- **Demo attempt 2 — FULL LIVE PASS** (session #2): fund agent 0.05 tQDAY
  (`0x7b6ddaaf…f8ffe`) → session #2 created (`0xa3be7026…006a79`, cap 10 /
  max 5, merchant-only, 7 days) → approve 10 tUSD8 (`0x1621245b…0ca753`) →
  invoice #1 paid 2.50 (`0xe7d6a7f7…4e166d`) → invoice #2 paid 1.00
  (`0xc15b940d…058368`) → 4 negatives all reverted (`AlreadyPaid`,
  `ExceedsPerPaymentCap`, `BadSignature`, `SessionIsRevoked`) → session
  revoked (`0x3b13ee11…3eb418b`). Final on-chain state verified by direct
  RPC reads: payer tUSD8 1.50, merchant 3.50, session #2 spent 3.50/10,
  revoked. All in `demo-results.json` (chain 44005, ok: true).
- **Cleanup:** orphaned session #1 revoked by the payer (tx
  `0xa2d1f17f…ecc5eba`, spent 0). Session counter now 2; both sessions revoked.
- **Funds left:** payer tQDAY 0.898, tUSD8 1.50 — no further claims possible
  (one-shot faucet), none needed.
- README.md "Live deployment" section filled with addresses + tx hashes +
  explorer links; dashboard (`index.html`) now shows the live state from
  `agentpay.config.json` + `demo-results.json` (no code change needed).

## Next steps (in order)

1. ~~Tatang runs the Discord faucet → verify balances~~ DONE.
2. ~~`node agent/deploy.mjs`~~ DONE. 3. ~~`node agent/demo.mjs` live~~ DONE.
4. ~~Record demo video~~ DONE 2 Dec 08:44 WIB — `agentpay-demo-video.mp4`
   (1280×720, h264, ~79s, 791 KB, md5 dcaaab15c5aaf3890dbdc3b9266f06dc;
   PIL-frames + ffmpeg concat, verbatim live output, frames visually checked;
   one fix applied after the check: the Token line now shows the real tUSD8
   address instead of a redaction artifact).
5. Ask Tatang to create GitHub repo `AgentPay` → push contents → enable Pages
   (repo root) → verify dashboard live.
6. Prepare DoraHacks submission package (repo link, demo link, video, docs);
   DO NOT submit without Tatang's explicit approval for that submission.
7. Deadline: 11 Dec 2026 15:00 WIB. Judging 12–14 Dec. Demo Day 15 Dec.

## Known residual risks

- ~~Real-RPC tx acceptance (legacy type-0) unproven~~ — PROVEN: deploy + 8
  live txs all accepted and confirmed.
- Explorer contract verification does not work — share addresses + exact commit.
- ~~Faucet one-shot budget~~ — SPENT as planned (deploy ~0.0011 + demo gas +
  2× 0.05 agent funding = ~0.102 tQDAY; 3.50 of 5.0 tUSD8 used). Remaining
  0.898 tQDAY / 1.50 tUSD8; no more live txs are planned except a possible
  re-recorded demo (not needed — the live run already succeeded).
