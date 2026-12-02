# AgentPay — Submission checklist (DoraHacks, Aevum Builder Challenge #1)

Deadline: Fri 11 Dec 2026 15:00 WIB. Judging 12–14 Dec. Demo Day 15 Dec 13:00 WIB (top 5 live).
Status 2 Dec 08:44 WIB: build + tests + LIVE deploy + LIVE demo + video DONE.
Remaining: GitHub repo (Tatang creates `AgentPay`) → push + Pages → Tatang reviews → submit.
DO NOT submit without Tatang's explicit approval for that specific submission.

## Live evidence (all verified on-chain 2 Dec 2026)
- AgentPay: 0x49c1205aecde88d2cd0122e67c7681711776bc6b (deploy tx 0x9ec014ce…79061, block 4646863)
- Demo: session #2, invoices #1 (2.50) + #2 (1.00) paid, 4 negatives reverted, session revoked; merchant received 3.50 tUSD8 — see demo-results.json + README "Live deployment"
- Video: agentpay-demo-video.mp4 (1280x720, ~79s, md5 dcaaab15c5aaf3890dbdc3b9266f06dc) — verbatim live terminal output, frames visually checked
- Funds left: 0.898 tQDAY / 1.50 tUSD8 (one-shot faucet, no further claims; none needed)

## DoraHacks submission fields (from HSK pattern — verify against the live form before submitting)
- [ ] Build name: AgentPay
- [ ] Tagline: Scoped, revocable invoice payments for AI agents on Aevum
- [ ] Description: full text from README.md (problem, architecture, flow, safety)
- [ ] GitHub repo (public): https://github.com/Omooii/AgentPay — REPO NOT CREATED YET (Tatang creates it; then push + enable Pages)
- [ ] Live demo link: GitHub Pages dashboard URL (after push + Pages enabled)
- [ ] Demo video: YouTube link (record AFTER the live demo run, terminal-style PIL + ffmpeg pattern)
- [ ] Track: Invoice Payments (+ Native AI Assistants)
- [ ] Team: solo, AbiTatang

## Evidence that must be live before submitting
- [ ] AgentPay contract address on Aevum testnet (chain 44005) + deploy tx hash
- [ ] Live demo run: session created, invoices paid (2.50 + 1.00 tUSD8), explorer links in demo-results.json
- [ ] README updated with live addresses + tx hashes (no local/anvil numbers presented as live)
- [ ] Dashboard live on GitHub Pages and showing the live state

## Order of work once unblocked (faucet claimed)
1. Verify balances (expect 1 tQDAY + 5 tUSD8) → 2. `node agent/deploy.mjs` → 3. `node agent/demo.mjs` live → 4. Record demo video → 5. Tatang creates repo `AgentPay` → push + Pages → 6. Submission package to Tatang for review → 7. Submit only on his explicit approval.
