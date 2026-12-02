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

## Audit fixes — applied 2 Dec 2026 (same morning, after Tatang asked for a professional-grade audit)

- Audit verdict was **FIX FIRST** (`AUDIT.md`: 0 Critical, 0 High, 3 Low,
  10 Info). Fixes applied by the build team, fork-validated, **no live
  transaction sent, nothing deployed**:
  - **A-01 (must-fix):** `ZeroMerchant` error + `if (inv.merchant == address(0))
    revert ZeroMerchant();` in `payInvoice` (after the payer check).
  - **A-04 (must-fix):** `ZeroAmount` error + `if (inv.amount == 0) revert
    ZeroAmount();`
  - **A-09:** `InvoicePaid` now carries indexed `sessionId` (merchant
    non-indexed to stay within the 3-topic limit); emit updated. Demo script
    does not decode the event — verified by grep.
  - **A-07:** `agent/demo.mjs` `agentPays` now verifies off-chain before
    submitting: merchant EIP-712 signature (`viem.verifyTypedData`), invoice
    expiry, payer match, merchant allowlist, `invoiceId` recomputation,
    zero-merchant / zero-amount.
  - **Demo amounts parameterizable:** `DEMO_INV1` / `DEMO_INV2` (decimal tUSD8,
    defaults 2.50 / 1.00); balance guard is now the actual spend, not the cap.
  - **Docs:** A-08 fixed (`paymentOf` → `getPayment`, event signature) in
    README + CONCEPT; new README threat-model section (A-02 self-deal, A-03
    revoke window, A-10 no pause, A-11 exact allowance, A-05/A-06 token
    assumption, A-13 throwaway agent key).
- Tests: A-01/A-04 PoCs converted to regression tests (same setup, now assert
  the revert; old tests renamed, not deleted); `A-01_BlockedWhenMerchantRestricted`
  now expects `ZeroMerchant`; new `testAudit_A09_InvoicePaidCarriesSessionId`.
- **Validation:** `forge build` clean; `forge test --fork-url
  https://rpc-test.qday.info` → **42 passed, 0 failed, 0 skipped** (19 unit +
  18 audit PoC + 2 fork + 3 audit fork). Mock anvil dry-runs of the fixed demo:
  defaults (spent 3.50) and `DEMO_INV1=1.00 DEMO_INV2=0.50` (spent 1.50) — both
  full passes. Live `demo-results.json` (chain 44005) backed up and restored
  byte-identical (md5 `384f82c41a2b2dce18f07f421db61254`).
- **Repo code is now the FIXED version; the live deployment (0x49C1…) is the
  pre-fix bytecode.** Redeploy + re-demo size is the owner's decision, still
  pending. Remaining budget unchanged: 0.898 tQDAY / 1.50 tUSD8.
- Repo + Pages went live in parallel (Tatang created `AgentPay` 09:01 WIB;
  23 files pushed, commit 15a1b840 + README fix e0e72857; Pages live at
  https://omooii.github.io/AgentPay/, verified HTTP 200).

## Next steps (in order)

1. ~~Tatang runs the Discord faucet → verify balances~~ DONE.
2. ~~`node agent/deploy.mjs`~~ DONE. 3. ~~`node agent/demo.mjs` live~~ DONE.
4. ~~Record demo video~~ DONE 2 Dec 08:44 WIB — `agentpay-demo-video.mp4`
   (1280×720, h264, ~79s, 791 KB, md5 dcaaab15c5aaf3890dbdc3b9266f06dc;
   PIL-frames + ffmpeg concat, verbatim live output, frames visually checked;
   one fix applied after the check: the Token line now shows the real tUSD8
   address instead of a redaction artifact).
5. ~~Tatang creates GitHub repo `AgentPay` → push contents → enable Pages~~
   DONE 2 Dec 09:01–09:09 WIB (repo created by Tatang; 23 files pushed;
   Pages live at https://omooii.github.io/AgentPay/).
6. **OWNER DECISION PENDING: redeploy the fixed contract + re-demo size.**
   Options: (a) redeploy + small re-demo `DEMO_INV1=1.00 DEMO_INV2=0.50`
   (spends exactly the remaining 1.50 tUSD8, zero margin); (b) redeploy only,
   keep the original live demo as evidence and note the redeploy in the README.
   The re-demo script needs no code change for (a) — proven on anvil.
7. Re-record the demo video if a live re-demo happens (the video shows the
   pre-fix deployment); re-push the fixed code to GitHub either way.
8. Prepare DoraHacks submission package (repo link, demo link, video, docs);
   DO NOT submit without Tatang's explicit approval for that submission.
9. Deadline: 11 Dec 2026 15:00 WIB. Judging 12–14 Dec. Demo Day 15 Dec.

## Known residual risks

- ~~Real-RPC tx acceptance (legacy type-0) unproven~~ — PROVEN: deploy + 8
  live txs all accepted and confirmed.
- Explorer contract verification does not work — share addresses + exact commit.
- ~~Faucet one-shot budget~~ — SPENT as planned (deploy ~0.0011 + demo gas +
  2× 0.05 agent funding = ~0.102 tQDAY; 3.50 of 5.0 tUSD8 used). Remaining
  0.898 tQDAY / 1.50 tUSD8; no more live txs are planned except a possible
  re-recorded demo (not needed — the live run already succeeded).

- **Tap-demo draft published by Tatang on YouTube 2 Dec 2026:** https://youtu.be/uLZhzUZRcF4 — title “AgentPay: Tap Your Phone, AI Pays with Stablecoin”. Verified live title/description. This is the draft/concept-simulation video; final video still follows redeploy + live re-demo.

- **Finishing recheck 2 Dec 2026 night:** `forge build` clean apart from known
  lint warnings; full fork suite re-run **42 passed, 0 failed, 0 skipped**.
  Local docs/dashboard corrected for AI-assisted self-audit wording, pre-fix
  live status, 42-test count, `getPayment`, current repo/Pages/YouTube draft
  links, and tap/NFC concept-simulation limits. No live transaction, redeploy,
  spend, GitHub push, or DoraHacks submission was made during that recheck.

- **Finishing corrections pushed to GitHub 2 Dec 2026 night** after Tatang's
  approval: AI-assisted self-audit wording, pre-fix live status, 42-test
  count, dashboard `getPayment`/clone URL, concept/checklist status, and
  tap/NFC simulation limits. No redeploy, testnet transaction, or DoraHacks
  submission was made.
