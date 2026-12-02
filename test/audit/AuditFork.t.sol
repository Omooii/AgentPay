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
    function allowance(address, address) external view returns (uint256);
    function approve(address, uint256) external returns (bool);
    function transferFrom(address, address, uint256) external returns (bool);
}

/// @notice Fork probes against the REAL tUSD8 on Aevum testnet (chain 44005).
/// Run: forge test --fork-url https://rpc-test.qday.info --match-path test/audit/AuditFork.t.sol
/// These are read-only probes on a local fork (deal() funds the test accounts;
/// no live funds move, no live state changes).
contract AuditForkTest is Test {
    address internal constant TUSD8 = 0x456569838f1d43009A91ebA4263147Afd7233483;
    address internal constant AGENTPAY = 0x49C1205aEcDe88d2Cd0122e67C7681711776BC6b;

    uint256 internal constant PAYER_KEY = 0x9A7E8;
    uint256 internal constant AGENT_KEY = 0xA6E47;
    uint256 internal constant MERCHANT_KEY = 0xB0B;

    address internal payer;
    address internal agent;
    address internal merchant;

    IRealUSD8 internal token;
    AgentPay internal pay;

    function setUp() public {
        if (TUSD8.code.length == 0) vm.skip(true);
        payer = vm.addr(PAYER_KEY);
        agent = vm.addr(AGENT_KEY);
        merchant = vm.addr(MERCHANT_KEY);
        token = IRealUSD8(TUSD8);
        // NOTE: use a FRESH local AgentPay on the fork (same bytecode as the
        // live one) so the probes do not touch the live deployment's sessions.
        pay = new AgentPay(TUSD8);
        deal(TUSD8, payer, 1_000_000_000);
        vm.prank(payer);
        token.approve(address(pay), 1_000_000_000);
    }

    /// @notice AUDIT A-01 (live impact): does the REAL tUSD8 allow a transfer
    ///         to address(0)? If it reverts, the zero-merchant signature bypass
    ///         cannot burn funds on the live deployment. If it succeeds, the
    ///         bypass burns payer funds exactly as in the local PoC.
    function testFork_ZeroAddressMerchantOnRealToken() public {
        vm.prank(payer);
        uint256 sessionId = pay.createSession(agent, address(0), 10_000_000, 5_000_000, block.timestamp + 7 days);

        uint256 expiresAt = block.timestamp + 1 days;
        bytes32 invId = keccak256(abi.encode(address(0), payer, 1_000_000, expiresAt, 1));
        AgentPay.Invoice memory inv = AgentPay.Invoice({
            invoiceId: invId,
            merchant: address(0),
            payer: payer,
            amount: 1_000_000,
            expiresAt: expiresAt,
            nonce: 1
        });
        // Garbage signature: r=0, s=0, v=27 -> ecrecover returns address(0).
        bytes memory sig = abi.encodePacked(bytes32(0), bytes32(0), uint8(27));

        uint256 payerBefore = token.balanceOf(payer);
        vm.prank(agent);
        try pay.payInvoice(sessionId, inv, sig) {
            emit log("REAL TOKEN: zero-merchant payInvoice SUCCEEDED (funds burned to address 0)");
            assertEq(token.balanceOf(address(0)), 1_000_000);
            assertEq(token.balanceOf(payer), payerBefore - 1_000_000);
            assertTrue(pay.getPayment(invId).paid);
        } catch {
            // Post-fix (2 Dec 2026) the contract itself reverts ZeroMerchant
            // before reaching the token; the token also blocks zero-address
            // transfers, so either layer stops the burn.
            emit log("REAL TOKEN: zero-merchant payInvoice REVERTED (contract ZeroMerchant guard / token blocks zero-address transfer)");
            assertEq(token.balanceOf(payer), payerBefore);
            assertFalse(pay.getPayment(invId).paid);
        }
    }

    /// @notice Direct probe: does real tUSD8 transferFrom to address(0) succeed?
    function testFork_ZeroAddressTransferDirect() public {
        vm.prank(payer);
        token.approve(address(this), 1_000_000);
        (bool ok, ) = TUSD8.call(
            abi.encodeWithSelector(IRealUSD8.transferFrom.selector, payer, address(0), 100_000)
        );
        emit log_named_string("transferFrom(payer -> 0x0) succeeded", ok ? "yes" : "no");
        if (ok) {
            assertEq(token.balanceOf(address(0)), 100_000);
        }
    }

    /// @notice The live deployment is byte-identical to the audited source
    ///         (verified off-chain: only the two immutable token slots differ).
    ///         Here we confirm the live contract answers as an AgentPay.
    function testFork_LiveDeploymentIsAgentPay() public view {
        AgentPay live = AgentPay(AGENTPAY);
        assertEq(address(live.token()), TUSD8);
        assertGt(live.sessionCounter(), 0); // live demo created sessions #1 and #2
        AgentPay.Session memory s2 = live.getSession(2);
        assertTrue(s2.revoked);
        assertEq(s2.spent, 3_500_000);
    }
}
