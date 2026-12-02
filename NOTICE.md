# NOTICE — third-party licenses

## Runtime / build dependencies

- **forge-std** (https://github.com/foundry-rs/forge-std) — MIT License.
  Used only for tests (`forge-std/Test.sol`). Copyright Foundry contributors.
- **viem** (https://github.com/wevm/viem, npm `viem@2.58.8`) — MIT License.
  Used by the demo agent script (`agent/`). Copyright Wevm contributors.

## What is NOT in this repo

- **Aevum Starter Kit** (https://github.com/qday-io/aevum-starter-kit, MIT, PQA Labs)
  was cloned for reference only. Its content failed an execution-risk check, the
  clone was stopped immediately, and **no file, snippet, script, or config from
  it was copied, built, installed, or used** in this project. The `kit/`
  directory is reference-only and excluded from the repository.
- The implementation follows the public Aevum documentation
  (https://aevum-starter-kit.vercel.app/docs), which is the specification for
  the chain, the tUSD8 token, the Checkout semantics, and the challenge rules.
  The docs' own guidance on the Checkout any-amount flaw is credited in
  `RESEARCH.md` and in the `AgentPay.sol` header.
- No other third-party code is vendored in this repo.
