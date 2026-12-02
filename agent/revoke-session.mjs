// Revoke one AgentPay session as the payer (task wallet).
// Usage: node revoke-session.mjs <sessionId>
// Used to clean up session #1, orphaned by the first live demo attempt
// (its agent key was a fresh throwaway that was never saved).
import { loadPayer, publicClient, walletClient, loadConfig, loadAbi, AEVUM } from "./lib.mjs";

const sessionId = BigInt(process.argv[2]);
const config = loadConfig();
if (!config?.agentPay) throw new Error("no agentpay.config.json — run deploy first");
const RPC = process.env.AEVUM_RPC || AEVUM.rpcUrls.default.http[0];
const CHAIN = { ...AEVUM, rpcUrls: { default: { http: [RPC] } } };
const payer = loadPayer();
const pub = publicClient(RPC, CHAIN);
const wallet = walletClient(payer, RPC, CHAIN);
const hash = await wallet.writeContract({
  address: config.agentPay, abi: loadAbi(), functionName: "revokeSession",
  args: [sessionId], type: "legacy",
});
const receipt = await pub.waitForTransactionReceipt({ hash });
console.log(`Session #${sessionId} revoked: ${hash} (status ${receipt.status})`);
