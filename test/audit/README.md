# Audit tests — how to run

```bash
cd ~/workspace/hackathons/aevum
export PATH="$HOME/.foundry/bin:$PATH"

# Local PoCs (17 tests, no network): findings A-01..A-06 + falsifications F-01..F-08
forge test --match-path test/audit/AuditPoC.t.sol -vv

# Fork probes against the REAL tUSD8 (3 tests, needs the Aevum RPC):
# - zero-merchant bypass vs the real token (A-01 live impact)
# - direct zero-address transferFrom probe
# - live deployment identity check (session #2 revoked, spent 3.50)
forge test --fork-url https://rpc-test.qday.info --match-path test/audit/AuditFork.t.sol -vvv

# Full suite (unit + fork + audit): 42 passed after post-audit fixes
forge test --fork-url https://rpc-test.qday.info
```

Notes:
- Fork tests use `deal()` on a local fork and deploy a FRESH AgentPay for the
  probes; they never touch the live deployment's sessions and move no live funds.
- `testAudit_A01_ZeroAddressMerchantBypass` PASSES because the bug is real.
  After the A-01 fix is applied, that test must be updated to assert the
  revert (`ZeroMerchant`) instead.
- Full report: `../AUDIT.md`.
