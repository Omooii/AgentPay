# AgentPay — Submission checklist (DoraHacks, Aevum Builder Challenge #1)

Deadline: 11 Dec 2026 15:00 WIB. Judging 12–14 Dec. Demo Day 15 Dec 13:00 WIB (top 5 live).
Status updated 3 Dec 2026: build, original pre-fix deploy/demo, fixed-contract
redeploy/small live demo, public repo, Pages dashboard, original demo recording,
draft tap-concept YouTube video, and final live demo video exist. Fixed code
passes 42/42 fork tests and is **live**. Final video:
`demo-final/agentpay-final-live-demo-2026-12-03.mp4` (68.840s, 1280×720);
final YouTube copy: `demo-final/YOUTUBE-COPY-FINAL.md`. Own-voice final video
uploaded by Tatang: https://youtu.be/zyoet-XMlNY (124.117s local file,
verified live title/description).
DO NOT submit without Tatang's explicit approval for that specific submission.

## Live evidence
### Current fixed deployment (verified 3 Dec 2026)
- AgentPay fixed deployment: 0x8415ef3c57c6f7aafd083555ef683f010e6e3c38
  (deploy tx 0x6aafe1aa…52cdd, block 4725739, chain 44005)
- tUSD8: 0x456569838f1d43009A91ebA4263147Afd7233483
- Demo: session #1, invoices #1 (0.50) + #2 (0.25) paid, 4 negatives reverted,
  session revoked; merchant received 0.75 tUSD8 — see demo-results.json,
  demo-results.fixed-2026-12-03.json, and verification-fixed-2026-12-03.json
- Final task-wallet funds: 0.846316288 tQDAY / 0.75 tUSD8 preserved

### Original pre-fix deployment (verified/recorded 2 Dec 2026)
- AgentPay pre-fix deployment: 0x49c1205aecde88d2cd0122e67c7681711776bc6b
  (deploy tx 0x9ec014ce…79061, block 4646863, chain 44005)
- Demo: session #2, invoices #1 (2.50) + #2 (1.00) paid, 4 negatives reverted,
  session revoked; merchant received 3.50 tUSD8 — see
  demo-results.pre-fix-2026-12-02.json
- Original video: agentpay-demo-video.mp4 (1280x720, 78.833s, md5
  dcaaab15c5aaf3890dbdc3b9266f06dc)
- Draft tap-concept video: https://youtu.be/uLZhzUZRcF4 — AI machine/phone tap
  is a concept simulation, not built NFC hardware
- Public repo: https://github.com/Omooii/AgentPay
- Dashboard: https://omooii.github.io/AgentPay/

## Audit wording
- [x] AUDIT.md corrected to “AI-assisted self-audit in a separate review
  session from the build … not an independent third-party audit.”
- [x] Push the audit-wording and finishing doc/dashboard corrections to GitHub
  after Tatang approved the push on 2 Dec 2026 night.

## Completed plan change
- [x] Faucet plan dropped on 3 Dec 2026; Tatang approved fixed redeploy plus
  0.50 + 0.25 tUSD8 demo, preserving 0.75 tUSD8.
- [x] Redeployed fixed contract and updated local config, README, dashboard,
  demo-results/evidence, and addresses/tx hashes.
- [x] Re-ran live demo at the approved size and independently verified final
  state and preserved reserve.

## Remaining before final submission
- [x] Push the 3 Dec fixed-deployment evidence/docs/dashboard updates to GitHub
  (commit `852452c5efdd91587cbf08de26e0176038036dbf`); read back all pushed
  files and verified GitHub Pages updated to the fixed dashboard/config/results.
- [x] Record final demo video using fixed-contract proof; keep draft/final
  and simulation/real-proof labels honest.
- [x] Tatang uploaded own-voice final demo video to YouTube:
  https://youtu.be/zyoet-XMlNY; live title/description verified.
- [ ] Do not spend the preserved 0.75 tUSD8 without Tatang's explicit approval.
- [ ] Verify DoraHacks live form fields and track selection.
- [ ] Tatang reviews the exact submission package and explicitly approves it.
- [ ] Submit only after that approval.

## DoraHacks fields to prepare
- Build name: AgentPay
- Tagline: Scoped, revocable invoice payments for AI agents on Aevum
- Description: final README text, including original pre-fix vs current
  fixed-live status and AI-assisted self-audit wording
- GitHub repo: https://github.com/Omooii/AgentPay
- Live demo: https://omooii.github.io/AgentPay/
- Demo video: https://youtu.be/zyoet-XMlNY
- Track: Invoice Payments (+ Native AI Assistants)
- Team: solo, AbiTatang
