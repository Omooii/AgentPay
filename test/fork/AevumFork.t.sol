// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Test.sol";
import "../../src/AgentPay.sol";

interface IRealUSD8 {
    function name() external view returns (string memory);
    function symbol() external view returns (string memory);
    function decimals() external view returns (uint8);
    function totalSupply() external view returns (uint256);
    function balanceOf(address) external view returns (uint256);
    function approve(address, uint256) external returns (bool);
    function transferFrom(address, address, uint256) external returns (bool);
}

/// @notice Fork tests against the REAL tUSD8 on Aevum testnet (chain 44005).
/// Run: forge test --fork-url https://rpc-test.qday.info --match-path test/fork/*
/// These tests also prove Shanghai-safety: foundry.toml sets evm_version =
/// "shanghai", so any Cancun opcode in AgentPay would revert here.
contract AevumForkTest is Test {
    address internal constant TUSD8 = 0x456569838f1d43009A91ebA4263147Afd7233483;

    uint256 internal constant PAYER_KEY = 0x9A7E8;
    uint256 internal constant AGENT_KEY = 0xA6E47;
    uint256 internal constant MERCHANT_KEY = 0xB0B;

    address internal payer;
    address internal agent;
    address internal merchant;

    IRealUSD8 internal token;
    AgentPay internal pay;

    function setUp() public {
        // Fork-only: without --fork-url the real tUSD8 has no code here.
        if (TUSD8.code.length == 0) vm.skip(true);
        payer = vm.addr(PAYER_KEY);
        agent = vm.addr(AGENT_KEY);
        merchant = vm.addr(MERCHANT_KEY);
        token = IRealUSD8(TUSD8);
        pay = new AgentPay(TUSD8);
        // Fund the payer with real tUSD8 on the fork.
        deal(TUSD8, payer, 1_000_000_000); // 1000 tUSD8
        vm.prank(payer);
        token.approve(address(pay), 1_000_000_000);
    }

    function testRealTokenMetadata() public view {
        assertEq(token.name(), "tUSD8");
        assertEq(token.symbol(), "tUSD8");
        assertEq(token.decimals(), 6);
        assertGt(token.totalSupply(), 0);
        assertEq(token.balanceOf(payer), 1_000_000_000);
    }

    function testPayWithRealToken() public {
        uint256 expiresAt = block.timestamp + 7 days;
        vm.prank(payer);
        uint256 sessionId = pay.createSession(agent, merchant, 10_000_000, 5_000_000, expiresAt);

        uint256 invExpires = block.timestamp + 1 days;
        bytes32 invId = keccak256(abi.encode(merchant, payer, 2_500_000, invExpires, 1));
        AgentPay.Invoice memory inv = AgentPay.Invoice({
            invoiceId: invId,
            merchant: merchant,
            payer: payer,
            amount: 2_500_000,
            expiresAt: invExpires,
            nonce: 1
        });

        bytes32 structHash = keccak256(
            abi.encode(pay.INVOICE_TYPEHASH(), inv.invoiceId, inv.merchant, inv.payer, inv.amount, inv.expiresAt, inv.nonce)
        );
        bytes32 digest = keccak256(abi.encodePacked("\x19\x01", pay.domainSeparator(), structHash));
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(MERCHANT_KEY, digest);
        bytes memory sig = abi.encodePacked(r, s, v);

        uint256 merchantBefore = token.balanceOf(merchant);
        vm.prank(agent);
        pay.payInvoice(sessionId, inv, sig);

        assertEq(token.balanceOf(merchant), merchantBefore + 2_500_000);
        assertTrue(pay.getPayment(invId).paid);
        assertEq(pay.getSession(sessionId).spent, 2_500_000);
    }
}
