// Shared helpers for the AgentPay demo. No secrets are ever printed.
// The payer (task wallet) key is read in-process from keypair.json only.
import { readFileSync, existsSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { dirname, join } from "node:path";
import {
  createPublicClient,
  createWalletClient,
  http,
  keccak256,
  encodeAbiParameters,
  parseAbiParameters,
} from "viem";
import { generatePrivateKey, privateKeyToAccount } from "viem/accounts";

export const AEVUM = {
  id: 44005,
  name: "Aevum Testnet",
  nativeCurrency: { name: "tQDAY", symbol: "tQDAY", decimals: 18 },
  rpcUrls: { default: { http: ["https://rpc-test.qday.info"] } },
  blockExplorers: { default: { name: "QDay Explorer", url: "https://explorer-test.qday.info" } },
};

export const TUSD8 = "0x456569838f1d43009A91ebA4263147Afd7233483";
export const EXPLORER = "https://explorer-test.qday.info";
export const txLink = (hash) => `${EXPLORER}/tx/${hash}`;
export const addressLink = (addr) => `${EXPLORER}/address/${addr}`;

const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..");

export function loadAbi() {
  const artifact = JSON.parse(
    readFileSync(join(ROOT, "out", "AgentPay.sol", "AgentPay.json"), "utf8")
  );
  return artifact.abi;
}

export const ERC20_ABI = [
  { name: "approve", type: "function", stateMutability: "nonpayable",
    inputs: [{ name: "spender", type: "address" }, { name: "amount", type: "uint256" }],
    outputs: [{ name: "", type: "bool" }] },
  { name: "allowance", type: "function", stateMutability: "view",
    inputs: [{ name: "owner", type: "address" }, { name: "spender", type: "address" }],
    outputs: [{ name: "", type: "uint256" }] },
  { name: "balanceOf", type: "function", stateMutability: "view",
    inputs: [{ name: "account", type: "address" }],
    outputs: [{ name: "", type: "uint256" }] },
  { name: "transfer", type: "function", stateMutability: "nonpayable",
    inputs: [{ name: "to", type: "address" }, { name: "amount", type: "uint256" }],
    outputs: [{ name: "", type: "bool" }] },
  { name: "decimals", type: "function", stateMutability: "view", inputs: [], outputs: [{ name: "", type: "uint8" }] },
  { name: "name", type: "function", stateMutability: "view", inputs: [], outputs: [{ name: "", type: "string" }] },
];

export const INVOICE_TYPES = {
  Invoice: [
    { name: "invoiceId", type: "bytes32" },
    { name: "merchant", type: "address" },
    { name: "payer", type: "address" },
    { name: "amount", type: "uint256" },
    { name: "expiresAt", type: "uint256" },
    { name: "nonce", type: "uint256" },
  ],
};

export function invoiceIdOf({ merchant, payer, amount, expiresAt, nonce }) {
  return keccak256(
    encodeAbiParameters(
      parseAbiParameters("address, address, uint256, uint256, uint256"),
      [merchant, payer, amount, expiresAt, nonce]
    )
  );
}

export function makeInvoice({ merchant, payer, amount, expiresAt, nonce }) {
  return {
    invoiceId: invoiceIdOf({ merchant, payer, amount, expiresAt, nonce }),
    merchant,
    payer,
    amount,
    expiresAt,
    nonce,
  };
}

/** Payer = the task wallet. Key is read in-process only, never logged. */
export function loadPayer() {
  const kp = JSON.parse(readFileSync(join(process.env.HOME, "workspace", "wallets", "evm-task", "keypair.json"), "utf8"));
  if (kp.address.toLowerCase() !== "0x0f9c24df885e525586dc3290255847f16a467ada") {
    throw new Error("keypair.json is not the task wallet — refusing to proceed");
  }
  return privateKeyToAccount(`0x${kp.private_key}`);
}

/** Fresh throwaway keypair for the demo agent / merchant. Holds no real funds. */
export function freshAccount() {
  return privateKeyToAccount(generatePrivateKey());
}

export function publicClient(rpcUrl, chain) {
  return createPublicClient({ chain, transport: http(rpcUrl) });
}

export function walletClient(account, rpcUrl, chain) {
  return createWalletClient({ account, chain, transport: http(rpcUrl) });
}

export function loadConfig() {
  const path = join(ROOT, "agentpay.config.json");
  if (!existsSync(path)) return null;
  return JSON.parse(readFileSync(path, "utf8"));
}

export const fmtUsd8 = (n) => `${(Number(n) / 1e6).toFixed(2)} tUSD8`;
export const fmtQday = (n) => `${(Number(n) / 1e18).toFixed(4)} tQDAY`;
