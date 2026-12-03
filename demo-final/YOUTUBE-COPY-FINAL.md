# AgentPay YouTube copy — final live demo

## Title
AgentPay Final Demo: Tap Your Phone, AI Pays with Stablecoin

## Description
AgentPay lets an AI agent pay merchant invoices with stablecoin, while the user keeps control of the spending limit.

In this final demo, a buyer taps a phone on an AI merchant machine. AgentPay verifies the signed invoice and spending cap, then pays in tUSD8 on the Aevum testnet.

The AI machine and phone-tap animation are a concept simulation; NFC hardware is not built yet. The payment proof is real: the fixed AgentPay contract paid 0.50 tUSD8 and then 0.25 tUSD8 on Aevum testnet. The session spent 0.75 of its 10.00 tUSD8 cap and was revoked. Replay, over-cap, tampered, and revoked payments were rejected.

Fixed AgentPay contract:
https://explorer-test.qday.info/address/0x8415ef3c57c6f7aafd083555ef683f010e6e3c38

Invoice #1 payment (0.50 tUSD8):
https://explorer-test.qday.info/tx/0x6b141c015a1db47943eeb7a24182577d0856209af12476c62102bb48f58da62b

Invoice #2 payment (0.25 tUSD8):
https://explorer-test.qday.info/tx/0x42f77829221512ab3bfc0aaff893ce0f32b5e56cad067cc5c8ba418e4fa6d129

The full Foundry fork suite passes 42 tests. The security review was an AI-assisted self-audit in a separate review session, not an independent third-party audit.

GitHub: https://github.com/Omooii/AgentPay
Live dashboard: https://omooii.github.io/AgentPay/
Draft concept video: https://youtu.be/uLZhzUZRcF4

#AgentPay #Aevum #Stablecoin #AIAgents #Web3 #Hackathon
