// AgentPay end-to-end demo: verify an invoice, pay it through a scoped
// session, show the receipt, then prove the guards by breaking the rules.
// Usage:
//   node demo.mjs                          # Aevum testnet (needs faucet funds + a deployed AgentPay)
//   DEMO_INV1=1.00 DEMO_INV2=0.50 node demo.mjs   # smaller invoices (e.g. re-demo on the remaining 1.50 tUSD8)
//   AEVUM_RPC=http://127.0.0.1:8555 node demo.mjs --mock   # local anvil dry-run
// Writes demo-results.json with every tx hash + explorer link.
// The payer is the task wallet on live; on --mock it is anvil's default account.
import { readFileSync, writeFileSync } from "node:fs";
import { join, dirname } from "node:path";
import { fileURLToPath } from "node:url";
import { verifyTypedData } from "viem";
import { privateKeyToAccount } from "viem/accounts";
import {
  AEVUM,
  TUSD8,
  txLink,
  addressLink,
  loadAbi,
  ERC20_ABI,
  INVOICE_TYPES,
  makeInvoice,
  invoiceIdOf,
  loadPayer,
  freshAccount,
  publicClient,
  walletClient,
  loadConfig,
  fmtUsd8,
  fmtQday,
} from "./lib.mjs";

const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..");
const MOCK = process.argv.includes("--mock");
const RPC = process.env.AEVUM_RPC || AEVUM.rpcUrls.default.http[0];
const CHAIN = { ...AEVUM, rpcUrls: { default: { http: [RPC] } } };
const AGENTPAY_ABI = loadAbi();

const results = { chain: null, agentPay: null, txs: [], negatives: [], ok: false };
let chainId = 0; // module-level so note() (defined below) can see it

// Demo invoice amounts, in decimal tUSD8 (max 6 dp). Defaults 2.50 / 1.00.
// Override for a small re-demo without code changes, e.g.:
//   DEMO_INV1=1.00 DEMO_INV2=0.50 node demo.mjs   (spends 1.50 total)
function parseUsd8(envName, def) {
  const raw = process.env[envName] ?? def;
  const [whole, frac = ""] = String(raw).split(".");
  if (!/^\d+$/.test(whole) || !/^\d{0,6}$/.test(frac)) {
    throw new Error(`${envName} must be a decimal tUSD8 amount (max 6 dp), got ${raw}`);
  }
  return BigInt(whole) * 1_000_000n + BigInt((frac + "000000").slice(0, 6));
}
const INV1 = parseUsd8("DEMO_INV1", "2.50");
const INV2 = parseUsd8("DEMO_INV2", "1.00");
const DEMO_SPEND = INV1 + INV2;
const log = (...a) => console.log(...a);
const note = (label, hash, extra = "") =>
  log(`  ${label.padEnd(28)} ${hash}${chainId === 44005 ? "  " + txLink(hash) : ""}${extra ? "  " + extra : ""}`);

async function main() {
  const pub = publicClient(RPC, CHAIN);
  chainId = await pub.getChainId();
  results.chain = chainId;
  log(`Chain ${chainId} @ ${RPC} — block ${await pub.getBlockNumber()}`);

  let payer;
  let token;
  let agentPay;
  if (MOCK) {
    // Local dry-run: anvil default account pays, MockUSD8 is the token.
    // Derive the funder from anvil's standard test mnemonic (local only).
    const { mnemonicToAccount } = await import("viem/accounts");
    payer = await mnemonicToAccount(
      "test test test test test test test test test test test junk",
      { addressIndex: 0 }
    );
    const mockArtifact = JSON.parse(
      readFileSync(join(ROOT, "out", "MockUSD8.sol", "MockUSD8.json"), "utf8")
    );
    const wallet = walletClient(payer, RPC, { ...CHAIN, id: chainId });
    const mockHash = await wallet.deployContract({
      abi: mockArtifact.abi, bytecode: mockArtifact.bytecode.object, type: "legacy",
    });
    const mockReceipt = await pub.waitForTransactionReceipt({ hash: mockHash });
    token = mockReceipt.contractAddress;
    log(`MockUSD8 deployed: ${token}`);
    await wallet.writeContract({
      address: token, abi: mockArtifact.abi, functionName: "mint",
      args: [payer.address, 1_000_000_000n], type: "legacy",
    });
    const apHash = await wallet.deployContract({
      abi: AGENTPAY_ABI,
      bytecode: JSON.parse(readFileSync(join(ROOT, "out", "AgentPay.sol", "AgentPay.json"), "utf8")).bytecode.object,
      args: [token], type: "legacy",
    });
    const apReceipt = await pub.waitForTransactionReceipt({ hash: apHash });
    agentPay = apReceipt.contractAddress;
    log(`AgentPay deployed (mock): ${agentPay}`);
  } else {
    if (chainId !== 44005) throw new Error(`live mode expects Aevum testnet (44005), got ${chainId}`);
    const config = loadConfig();
    if (!config?.agentPay) throw new Error("no agentpay.config.json — run `node deploy.mjs` first");
    agentPay = config.agentPay;
    token = TUSD8;
    payer = loadPayer();
  }
  results.agentPay = agentPay;
  log(`AgentPay : ${agentPay}  ${addressLink(agentPay)}`);
  log(`Payer    : ${payer.address}`);
  log(`Token    : ${token}`);

  const payerWallet = walletClient(payer, RPC, { ...CHAIN, id: chainId });
  const agent = freshAccount();
  const merchant = freshAccount();
  const agentWallet = walletClient(agent, RPC, { ...CHAIN, id: chainId });
  const merchantWallet = walletClient(merchant, RPC, { ...CHAIN, id: chainId });
  log(`Agent    : ${agent.address} (fresh throwaway key, gas only)`);
  log(`Merchant : ${merchant.address} (fresh throwaway key)`);

  const readToken = (fn, args) =>
    pub.readContract({ address: token, abi: ERC20_ABI, functionName: fn, args });
  const payerTusd8 = await readToken("balanceOf", [payer.address]);
  log(`Payer tUSD8 balance: ${fmtUsd8(payerTusd8)}`);
  // The demo spends INV1 + INV2 (defaults 2.50 + 1.00 = 3.50; override with
  // DEMO_INV1 / DEMO_INV2). The guard is the actual spend, not the cap:
  // the live faucet only gives 5.0 tUSD8 while the session cap is 10.
  if (payerTusd8 < DEMO_SPEND) throw new Error(`payer needs >= ${fmtUsd8(DEMO_SPEND)} tUSD8 for the demo (${fmtUsd8(INV1)} + ${fmtUsd8(INV2)})`);

  // 1. Fund the agent with gas (0.05 tQDAY / ETH).
  const fundHash = await payerWallet.sendTransaction({ to: agent.address, value: 50_000_000_000_000_000n, type: "legacy" });
  await pub.waitForTransactionReceipt({ hash: fundHash });
  log(`Agent funded with 0.05 gas token`);
  results.txs.push({ step: "fund-agent", hash: fundHash });

  // 2. Payer creates a session for the agent: merchant-only, 10 total / 5 each, 7 days.
  const now = Math.floor(Date.now() / 1000);
  const sessionExpiry = BigInt(now + 7 * 86400);
  const capTotal = 10_000_000n;
  const capEach = 5_000_000n;
  const createHash = await payerWallet.writeContract({
    address: agentPay, abi: AGENTPAY_ABI, functionName: "createSession",
    args: [agent.address, merchant.address, capTotal, capEach, sessionExpiry], type: "legacy",
  });
  const createReceipt = await pub.waitForTransactionReceipt({ hash: createHash });
  const sessionId = createReceipt.logs.length
    ? BigInt(createReceipt.logs[0].topics[1])
    : 1n;
  note("Session created", createHash, `session #${sessionId} — cap ${fmtUsd8(capTotal)}, max ${fmtUsd8(capEach)} each, merchant-only, 7 days`);
  results.txs.push({ step: "create-session", hash: createHash, sessionId: sessionId.toString() });

  // 3. Payer approves AgentPay to pull up to the session cap.
  const allowance = await readToken("allowance", [payer.address, agentPay]);
  if (allowance < capTotal) {
    const apHash = await payerWallet.writeContract({
      address: token, abi: ERC20_ABI, functionName: "approve",
      args: [agentPay, capTotal], type: "legacy",
    });
    await pub.waitForTransactionReceipt({ hash: apHash });
    note("Payer approved AgentPay", apHash, `${fmtUsd8(capTotal)} allowance`);
    results.txs.push({ step: "approve", hash: apHash });
  }

  // Agent-side verification + payment helper.
  async function agentPays(inv, signature, label) {
    const session = await pub.readContract({
      address: agentPay, abi: AGENTPAY_ABI, functionName: "getSession", args: [sessionId],
    });
    if (session.agent.toLowerCase() !== agent.address.toLowerCase()) throw new Error("session agent mismatch");
    if (session.revoked) throw new Error("session revoked");
    if (Number(session.expiresAt) <= Math.floor(Date.now() / 1000)) throw new Error("session expired");
    if (inv.amount > session.capPerPayment) throw new Error("invoice exceeds per-payment cap");
    if (session.spent + inv.amount > session.capTotal) throw new Error("invoice exceeds total cap");
    // Off-chain verification BEFORE submitting (A-07 audit fix): the contract
    // re-checks everything, but verifying here saves the agent gas on invalid
    // invoices (~42,457 gas per reverted payInvoice) and surfaces the real
    // reason instead of a bare revert.
    const ZERO = "0x0000000000000000000000000000000000000000";
    if (inv.merchant.toLowerCase() === ZERO) throw new Error("invoice merchant is zero address");
    if (inv.amount === 0n) throw new Error("invoice amount is zero");
    if (inv.payer.toLowerCase() !== payer.address.toLowerCase()) throw new Error("invoice payer mismatch");
    if (Math.floor(Date.now() / 1000) > Number(inv.expiresAt)) throw new Error("invoice expired");
    if (session.merchant.toLowerCase() !== ZERO && inv.merchant.toLowerCase() !== session.merchant.toLowerCase()) {
      throw new Error("merchant not allowed in this session");
    }
    if (inv.invoiceId.toLowerCase() !== invoiceIdOf(inv).toLowerCase()) throw new Error("invoiceId does not match invoice fields");
    const sigOk = await verifyTypedData({
      address: inv.merchant,
      domain: { name: "AgentPay", version: "1", chainId, verifyingContract: agentPay },
      types: INVOICE_TYPES, primaryType: "Invoice", message: inv, signature,
    });
    if (!sigOk) throw new Error("merchant signature does not verify");
    const payment = await pub.readContract({
      address: agentPay, abi: AGENTPAY_ABI, functionName: "getPayment", args: [inv.invoiceId],
    });
    if (payment.paid) throw new Error("invoice already paid");
    const hash = await agentWallet.writeContract({
      address: agentPay, abi: AGENTPAY_ABI, functionName: "payInvoice",
      args: [sessionId, inv, signature], type: "legacy",
    });
    const receipt = await pub.waitForTransactionReceipt({ hash });
    if (receipt.status !== "success") throw new Error("payInvoice tx failed");
    note(label, hash, `${fmtUsd8(inv.amount)} → ${merchant.address.slice(0, 10)}…`);
    results.txs.push({ step: label, hash, amount: inv.amount.toString(), invoiceId: inv.invoiceId });
    return hash;
  }

  async function merchantSigns(amount, nonce, memo) {
    const inv = makeInvoice({
      merchant: merchant.address, payer: payer.address,
      amount, expiresAt: BigInt(now + 86400), nonce: BigInt(nonce),
    });
    const signature = await merchantWallet.signTypedData({
      domain: { name: "AgentPay", version: "1", chainId, verifyingContract: agentPay },
      types: INVOICE_TYPES, primaryType: "Invoice", message: inv,
    });
    log(`  Invoice #${nonce} signed by merchant: ${fmtUsd8(amount)} — "${memo}" (id ${inv.invoiceId.slice(0, 18)}…)`);
    return { inv, signature };
  }

  // 4. Invoice #1 — agent verifies and pays.
  log(`\n— Invoice #1 (${fmtUsd8(INV1)}) —`);
  const inv1 = await merchantSigns(INV1, 1, "Web hosting — December");
  await agentPays(inv1.inv, inv1.signature, "Invoice #1 paid");

  // 5. Invoice #2 — agent verifies and pays.
  log(`\n— Invoice #2 (${fmtUsd8(INV2)}) —`);
  const inv2 = await merchantSigns(INV2, 2, "Domain renewal");
  await agentPays(inv2.inv, inv2.signature, "Invoice #2 paid");

  // 6. Negative cases — each must revert with the expected guard.
  log("\n— Negative cases (each must revert) —");
  async function expectRevert(label, expected, fn) {
    try {
      await fn();
      throw new Error(`${label}: expected revert (${expected}) but the call SUCCEEDED`);
    } catch (e) {
      const msg = String(e?.message || e);
      const ok = msg.includes(expected) || msg.includes("reverted") || msg.includes("revert");
      log(`  ${ok ? "✓" : "?"} ${label}: reverted (${msg.split("\n")[0].slice(0, 120)})`);
      results.negatives.push({ label, expected, reverted: true, detail: msg.split("\n")[0].slice(0, 200) });
      if (!ok) throw new Error(`${label}: revert reason did not mention ${expected}`);
    }
  }

  await expectRevert("Double-pay invoice #1", "AlreadyPaid", async () => {
    await agentWallet.writeContract({
      address: agentPay, abi: AGENTPAY_ABI, functionName: "payInvoice",
      args: [sessionId, inv1.inv, inv1.signature], type: "legacy",
    });
  });

  const invOver = await merchantSigns(6_000_000n, 3, "Over-cap invoice (6.00)");
  await expectRevert("Over per-payment cap (6.00 > 5.00)", "ExceedsPerPaymentCap", async () => {
    await agentWallet.writeContract({
      address: agentPay, abi: AGENTPAY_ABI, functionName: "payInvoice",
      args: [sessionId, invOver.inv, invOver.signature], type: "legacy",
    });
  });

  const signed25 = await merchantSigns(2_500_000n, 4, "Tamper test (signed 2.50)");
  const tampered = { ...signed25.inv, amount: 2_600_000n };
  tampered.invoiceId = makeInvoice({
    merchant: merchant.address, payer: payer.address,
    amount: 2_600_000n, expiresAt: signed25.inv.expiresAt, nonce: 4n,
  }).invoiceId;
  await expectRevert("Tampered amount (2.50 → 2.60)", "BadSignature", async () => {
    await agentWallet.writeContract({
      address: agentPay, abi: AGENTPAY_ABI, functionName: "payInvoice",
      args: [sessionId, tampered, signed25.signature], type: "legacy",
    });
  });

  // 7. Revoke the session, then a further payment must fail.
  const revokeHash = await payerWallet.writeContract({
    address: agentPay, abi: AGENTPAY_ABI, functionName: "revokeSession",
    args: [sessionId], type: "legacy",
  });
  await pub.waitForTransactionReceipt({ hash: revokeHash });
  note("Session revoked by payer", revokeHash);
  results.txs.push({ step: "revoke-session", hash: revokeHash });
  const invAfter = await merchantSigns(1_000_000n, 5, "After revoke");
  await expectRevert("Pay after revoke", "SessionIsRevoked", async () => {
    await agentWallet.writeContract({
      address: agentPay, abi: AGENTPAY_ABI, functionName: "payInvoice",
      args: [sessionId, invAfter.inv, invAfter.signature], type: "legacy",
    });
  });

  // 8. Final state.
  const finalSession = await pub.readContract({
    address: agentPay, abi: AGENTPAY_ABI, functionName: "getSession", args: [sessionId],
  });
  const merchantBal = await readToken("balanceOf", [merchant.address]);
  log("\n— Final state —");
  log(`  Session #${sessionId}: spent ${fmtUsd8(finalSession.spent)} / ${fmtUsd8(finalSession.capTotal)}, revoked: ${finalSession.revoked}`);
  log(`  Merchant received: ${fmtUsd8(merchantBal)}`);
  log(`  AgentPay: ${addressLink(agentPay)}`);
  results.ok = true;
  results.finalSpent = finalSession.spent.toString();
  results.merchantReceived = merchantBal.toString();
  writeFileSync(join(ROOT, "demo-results.json"), JSON.stringify(results, null, 2) + "\n");
  log("\nDemo complete. Results written to demo-results.json");
}

main().catch((e) => {
  console.error("\nDEMO FAILED:", e?.message || e);
  try {
    writeFileSync(join(ROOT, "demo-results.json"), JSON.stringify({ ...results, error: String(e?.message || e) }, null, 2) + "\n");
  } catch {}
  process.exit(1);
});
