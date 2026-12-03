# AgentPay — DoraHacks submission package

Prepared 3 Dec 2026 for Tatang's explicit approval. **Not submitted yet.**

## Build name
AgentPay

## Tagline
Scoped, revocable invoice payments for AI agents on Aevum

## Track
Invoice Payments (also relevant to Native AI Assistants)

## Team
Solo — AbiTatang

## Description
AgentPay lets an AI agent pay merchant invoices with stablecoin without giving the agent control of the user's whole wallet.

The user creates a scoped on-chain session for one agent, optionally restricted to one merchant, with a total cap, a per-payment cap, and an expiry. The merchant signs an EIP-712 invoice quote binding the invoice ID, merchant, payer, amount, expiry, and nonce. The agent verifies the quote off-chain, then calls `payInvoice`. The contract re-checks the session, caps, expiry, signature, and unpaid status, then transfers exactly the signed tUSD8 amount from the payer to the merchant. The user can revoke the session at any time, and every payment leaves an on-chain receipt.

The fixed AgentPay contract is live on Aevum testnet (chain 44005) at `0x8415ef3c57c6f7aafd083555ef683f010e6e3c38`. In the live demo, session #1 had a 10.00 tUSD8 total cap and 5.00 tUSD8 per-payment cap. It paid invoices of 0.50 tUSD8 and 0.25 tUSD8, spent 0.75 of 10.00 tUSD8, and was revoked. Replay, over-cap, tampered-amount, and revoked-session payments were all rejected.

The full Foundry fork suite passes 42 tests. The security review was an AI-assisted self-audit in a separate review session, not an independent third-party audit. It found 0 Critical and 0 High issues; the Low findings were fixed before the current deployment.

The AI merchant machine and phone-tap scene in the video are a clearly labelled concept simulation; NFC hardware is not built yet. The contract, payments, rejections, session revocation, and test results shown are real testnet evidence.

## Links
- GitHub: https://github.com/Omooii/AgentPay
- Live dashboard: https://omooii.github.io/AgentPay/
- Final demo video: https://youtu.be/zyoet-XMlNY
- Fixed contract: https://explorer-test.qday.info/address/0x8415ef3c57c6f7aafd083555ef683f010e6e3c38
- Deploy transaction: https://explorer-test.qday.info/tx/0x6aafe1aacb7f73bfa1f31297788d6b39db5b34194b3eb2807721c435e9852cdd
- Invoice #1 payment (0.50 tUSD8): https://explorer-test.qday.info/tx/0x6b141c015a1db47943eeb7a24182577d0856209af12476c62102bb48f58da62b
- Invoice #2 payment (0.25 tUSD8): https://explorer-test.qday.info/tx/0x42f77829221512ab3bfc0aaff893ce0f32b5e56cad067cc5c8ba418e4fa6d129

## Technologies
Solidity, Foundry, Node.js, viem, EIP-712, tUSD8, Aevum testnet (chain 44005), GitHub Pages.

## Approval wording for Tatang
"Setuju submit AgentPay ke DoraHacks dengan paket ini."
