# AgentPay — Submission checklist (DoraHacks, Aevum Builder Challenge #1)

Deadline: 11 Dec 2026 15:00 WIB. Judging 12–14 Dec. Demo Day 15 Dec 13:00 WIB (top 5 live).
Status rechecked 2 Dec 2026 night: build, live pre-fix deploy/demo, public repo,
Pages dashboard, original demo recording, and draft tap-concept YouTube video exist.
Fixed repo code passes 42/42 fork tests but is **not live yet**.
DO NOT submit without Tatang's explicit approval for that specific submission.

## Live evidence (verified/recorded 2 Dec 2026)
- AgentPay pre-fix deployment: 0x49c1205aecde88d2cd0122e67c7681711776bc6b
  (deploy tx 0x9ec014ce…79061, block 4646863, chain 44005)
- tUSD8: 0x456569838f1d43009A91ebA4263147Afd7233483
- Demo: session #2, invoices #1 (2.50) + #2 (1.00) paid, 4 negatives reverted,
  session revoked; merchant received 3.50 tUSD8 — see demo-results.json
- Original video: agentpay-demo-video.mp4 (1280x720, 78.833s, md5
  dcaaab15c5aaf3890dbdc3b9266f06dc)
- Draft tap-concept video: https://youtu.be/uLZhzUZRcF4 — AI machine/phone tap
  is a concept simulation, not built NFC hardware
- Recorded remaining funds: 0.898 tQDAY / 1.50 tUSD8
- Public repo: https://github.com/Omooii/AgentPay
- Dashboard: https://omooii.github.io/AgentPay/

## Audit wording
- [x] AUDIT.md corrected to “AI-assisted self-audit in a separate review
  session from the build … not an independent third-party audit.”
- [x] Push the audit-wording and finishing doc/dashboard corrections to GitHub
  after Tatang approved the push on 2 Dec 2026 night.

## Remaining before final submission
- [ ] Retry Discord faucet on 3 Dec 2026 if Tatang chooses; it may refuse because
  it is once per Discord account and once per address.
- [ ] Redeploy fixed contract only with Tatang's approval; update config,
  README, dashboard, demo-results/evidence, and addresses/tx hashes.
- [ ] Re-run live demo at an approved size; do not spend the remaining 1.50
  tUSD8 without Tatang's explicit decision.
- [ ] Record/upload final demo video after redeploy/re-demo; keep draft/final
  and simulation/real-proof labels honest.
- [ ] Verify DoraHacks live form fields and track selection.
- [ ] Tatang reviews the exact submission package and explicitly approves it.
- [ ] Submit only after that approval.

## DoraHacks fields to prepare
- Build name: AgentPay
- Tagline: Scoped, revocable invoice payments for AI agents on Aevum
- Description: final README text, including pre-fix vs fixed-live status at
  submission time and AI-assisted self-audit wording
- GitHub repo: https://github.com/Omooii/AgentPay
- Live demo: https://omooii.github.io/AgentPay/
- Demo video: final YouTube link after redeploy/re-demo
- Track: Invoice Payments (+ Native AI Assistants)
- Team: solo, AbiTatang
