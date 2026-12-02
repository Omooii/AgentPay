// Deploy AgentPay to Aevum testnet (or a local anvil fork for dry-runs).
// Usage:
//   node deploy.mjs                       # Aevum testnet, needs faucet funds
//   AEVUM_RPC=http://127.0.0.1:8555 node deploy.mjs   # local anvil
// Writes agentpay.config.json with the deployed address + tx hash.
// The payer is the task wallet; its key is read in-process only, never printed.
import { readFileSync, writeFileSync } from "node:fs";
import { join, dirname } from "node:path";
import { fileURLToPath } from "node:url";
import {
  AEVUM,
  TUSD8,
  EXPLORER,
  txLink,
  addressLink,
  loadAbi,
  loadPayer,
  publicClient,
  walletClient,
} from "./lib.mjs";

const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..");
const RPC = process.env.AEVUM_RPC || AEVUM.rpcUrls.default.http[0];
const CHAIN = { ...AEVUM, rpcUrls: { default: { http: [RPC] } } };

const artifact = JSON.parse(
  readFileSync(join(ROOT, "out", "AgentPay.sol", "AgentPay.json"), "utf8")
);
const BYTECODE = artifact.bytecode.object;
if (!BYTECODE || BYTECODE === "0x") {
  throw new Error("AgentPay bytecode missing — run `forge build` first");
}

const payer = loadPayer();
const pub = publicClient(RPC, CHAIN);
const wallet = walletClient(payer, RPC, CHAIN);

console.log(`RPC        : ${RPC}`);
console.log(`Chain      : ${CHAIN.id} (${CHAIN.name})`);
console.log(`Payer      : ${payer.address}`);
console.log(`tUSD8      : ${TUSD8}`);

const chainId = await pub.getChainId();
if (chainId !== CHAIN.id) throw new Error(`chainId mismatch: RPC says ${chainId}, expected ${CHAIN.id}`);
const block = await pub.getBlockNumber();
console.log(`Block      : ${block}`);

const tqday = await pub.getBalance({ address: payer.address });
console.log(`tQDAY bal  : ${tqday} wei (${Number(tqday) / 1e18} tQDAY)`);
if (tqday === 0n) {
  throw new Error(
    "Payer has 0 tQDAY — claim the Discord faucet first (/faucet <address> in QDay Discord). " +
      "The web faucet cannot pay this address (no ETH/USDT/USDC on Ethereum mainnet)."
  );
}
const tusd8 = await pub.readContract({
  address: TUSD8,
  abi: [{ name: "balanceOf", type: "function", stateMutability: "view",
    inputs: [{ name: "account", type: "address" }], outputs: [{ name: "", type: "uint256" }] }],
  functionName: "balanceOf",
  args: [payer.address],
});
console.log(`tUSD8 bal  : ${tusd8} (${Number(tusd8) / 1e6} tUSD8)`);

// Legacy (type 0) transaction, like QDay's own faucet and the kit's scripts.
const hash = await wallet.deployContract({
  abi: loadAbi(),
  bytecode: BYTECODE,
  args: [TUSD8],
  type: "legacy",
});
console.log(`Deploy tx  : ${hash}  ${txLink(hash)}`);
const receipt = await pub.waitForTransactionReceipt({ hash });
if (receipt.status !== "success") throw new Error(`deploy failed (status ${receipt.status})`);
const agentPay = receipt.contractAddress;
console.log(`AgentPay   : ${agentPay}  ${addressLink(agentPay)}`);
console.log(`Block      : ${receipt.blockNumber}  gas used: ${receipt.gasUsed}`);

const config = {
  agentPay,
  chainId: CHAIN.id,
  rpc: RPC,
  explorer: EXPLORER,
  tusd8: TUSD8,
  deployTx: hash,
  deployBlock: Number(receipt.blockNumber),
  deployedAt: new Date().toISOString(),
};
writeFileSync(join(ROOT, "agentpay.config.json"), JSON.stringify(config, null, 2) + "\n");
console.log("Config written to agentpay.config.json");
