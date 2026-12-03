# AgentPay final live demo — narration and honesty notes

Final video: `agentpay-final-live-demo-2026-12-03.mp4`
Narration audio: `narration-final-en.mp3`
Build script: `build_final_demo.py`
Format verified with ffprobe: 68.840 seconds, 1280×720, H.264 at 24 fps,
AAC mono 24 kHz, 1,738,930 bytes.

## Narration

Hi, I am Tatang. This is AgentPay. AI agents can buy things, but they should not control my whole wallet. Here is the concept. I tap my phone on an AI merchant machine. This tap is a simulation, not built hardware yet. The machine sends a signed invoice for zero point five t U S D eight. AgentPay checks the merchant, amount, expiry, payer, and my spending limit. Now the proof is live. The fixed AgentPay contract paid zero point five, then zero point two five t U S D eight on Aevum testnet. The session spent zero point seven five of ten, then I revoked it. Replay, over-cap, tampered, and revoked payments were rejected. Forty-two fork tests passed. The review was an AI-assisted self-audit, not an independent audit. The terminal must also be audited. It can request payment, but it cannot control user funds. The agent can pay. I control the limit, and I can revoke access.

## Real proof shown

- Fixed AgentPay contract:
  `0x8415ef3c57c6f7aafd083555ef683f010e6e3c38`.
- Deploy transaction:
  `0x6aafe1aacb7f73bfa1f31297788d6b39db5b34194b3eb2807721c435e9852cdd`,
  block 4725739, Aevum testnet chain 44005.
- Session #1: total cap 10.00 tUSD8, per-payment maximum 5.00 tUSD8.
- Invoice #1 paid 0.50 tUSD8:
  `0x6b141c015a1db47943eeb7a24182577d0856209af12476c62102bb48f58da62b`.
- Invoice #2 paid 0.25 tUSD8:
  `0x42f77829221512ab3bfc0aaff893ce0f32b5e56cad067cc5c8ba418e4fa6d129`.
- Session spent 0.75 / 10.00 tUSD8 and was revoked; merchant received
  0.75 tUSD8; task-wallet reserve preserved exactly 0.75 tUSD8.
- Negative cases reverted: `AlreadyPaid`, `ExceedsPerPaymentCap`,
  `BadSignature`, and `SessionIsRevoked`.
- Full Foundry fork suite: 42 passed, 0 failed, 0 skipped.
- Audit wording is exact: AI-assisted self-audit in a separate review
  session, not an independent third-party audit.

## Concept simulation only

- AI merchant machine, phone tap, and NFC-style transfer animation.
- Hardware is not built yet. The video labels this clearly as
  “SIMULATION — NOT BUILT HARDWARE.”
- No NFC hardware, merchant terminal, or live phone tap is claimed.

## Historical evidence

- The original pre-fix deployment/demo remains historical evidence only.
- This final video centers the fixed-contract live proof above.
- No new blockchain transaction was sent and no reserve was spent while
  making this video.
