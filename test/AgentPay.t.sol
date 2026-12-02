// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Test.sol";
import "../src/AgentPay.sol";
import "./MockUSD8.sol";

contract AgentPayTest is Test {
    MockUSD8 internal token;
    AgentPay internal pay;

    uint256 internal constant PAYER_KEY = 0x9A7E8;
    uint256 internal constant AGENT_KEY = 0xA6E47;
    uint256 internal constant MERCHANT_KEY = 0xB0B;
    uint256 internal constant OTHER_KEY = 0x0BAD;

    address internal payer;
    address internal agent;
    address internal merchant;
    address internal other;

    uint256 internal constant CAP_TOTAL = 10_000_000; // 10 tUSD8
    uint256 internal constant CAP_EACH = 5_000_000; // 5 tUSD8

    function setUp() public {
        payer = vm.addr(PAYER_KEY);
        agent = vm.addr(AGENT_KEY);
        merchant = vm.addr(MERCHANT_KEY);
        other = vm.addr(OTHER_KEY);

        token = new MockUSD8();
        pay = new AgentPay(address(token));

        token.mint(payer, 1_000_000_000); // 1000 tUSD8
        vm.prank(payer);
        token.approve(address(pay), 1_000_000_000);
    }

    // ------------------------------------------------------------ helpers
    function _invoice(uint256 amount, uint256 nonce, uint256 expiresAt) internal view returns (AgentPay.Invoice memory) {
        bytes32 id = keccak256(abi.encode(merchant, payer, amount, expiresAt, nonce));
        return AgentPay.Invoice({
            invoiceId: id,
            merchant: merchant,
            payer: payer,
            amount: amount,
            expiresAt: expiresAt,
            nonce: nonce
        });
    }

    function _sign(AgentPay.Invoice memory inv, uint256 key) internal view returns (bytes memory) {
        bytes32 structHash = keccak256(
            abi.encode(
                pay.INVOICE_TYPEHASH(),
                inv.invoiceId,
                inv.merchant,
                inv.payer,
                inv.amount,
                inv.expiresAt,
                inv.nonce
            )
        );
        bytes32 digest = keccak256(abi.encodePacked("\x19\x01", pay.domainSeparator(), structHash));
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(key, digest);
        return abi.encodePacked(r, s, v);
    }

    function _session() internal returns (uint256 sessionId) {
        vm.prank(payer);
        sessionId = pay.createSession(agent, merchant, CAP_TOTAL, CAP_EACH, block.timestamp + 7 days);
    }

    function _pay(uint256 sessionId, AgentPay.Invoice memory inv, bytes memory sig) internal {
        vm.prank(agent);
        pay.payInvoice(sessionId, inv, sig);
    }

    // ------------------------------------------------------------ sessions
    function testCreateSession() public {
        uint256 id = _session();
        AgentPay.Session memory s = pay.getSession(id);
        assertEq(s.payer, payer);
        assertEq(s.agent, agent);
        assertEq(s.merchant, merchant);
        assertEq(s.capTotal, CAP_TOTAL);
        assertEq(s.capPerPayment, CAP_EACH);
        assertEq(s.spent, 0);
        assertFalse(s.revoked);
        assertEq(pay.remainingCap(id), CAP_TOTAL);
    }

    function testCreateSessionReverts() public {
        vm.startPrank(payer);
        vm.expectRevert(AgentPay.ZeroAgent.selector);
        pay.createSession(address(0), merchant, CAP_TOTAL, CAP_EACH, block.timestamp + 1 days);

        vm.expectRevert(AgentPay.ZeroCap.selector);
        pay.createSession(agent, merchant, 0, CAP_EACH, block.timestamp + 1 days);

        vm.expectRevert(AgentPay.PerPaymentCapExceedsTotal.selector);
        pay.createSession(agent, merchant, 1_000_000, 2_000_000, block.timestamp + 1 days);

        vm.expectRevert(AgentPay.ExpiredSession.selector);
        pay.createSession(agent, merchant, CAP_TOTAL, CAP_EACH, block.timestamp - 1);
        vm.stopPrank();
    }

    function testRevokeSession() public {
        uint256 id = _session();
        vm.prank(other);
        vm.expectRevert(AgentPay.NotSessionPayer.selector);
        pay.revokeSession(id);

        vm.prank(payer);
        pay.revokeSession(id);
        assertTrue(pay.getSession(id).revoked);

        vm.prank(payer);
        vm.expectRevert(AgentPay.SessionIsRevoked.selector);
        pay.revokeSession(id);
    }

    // ------------------------------------------------------------ happy path
    function testPayInvoiceHappyPath() public {
        uint256 id = _session();
        AgentPay.Invoice memory inv = _invoice(2_500_000, 1, block.timestamp + 1 days);
        bytes memory sig = _sign(inv, MERCHANT_KEY);

        uint256 merchantBefore = token.balanceOf(merchant);
        _pay(id, inv, sig);

        assertEq(token.balanceOf(merchant), merchantBefore + 2_500_000);
        assertEq(token.balanceOf(payer), 1_000_000_000 - 2_500_000);
        AgentPay.Payment memory p = pay.getPayment(inv.invoiceId);
        assertTrue(p.paid);
        assertEq(p.amount, 2_500_000);
        assertEq(p.agent, agent);
        assertEq(pay.getSession(id).spent, 2_500_000);
        assertEq(pay.remainingCap(id), CAP_TOTAL - 2_500_000);
    }

    function testPayTwoInvoices() public {
        uint256 id = _session();
        AgentPay.Invoice memory inv1 = _invoice(2_500_000, 1, block.timestamp + 1 days);
        AgentPay.Invoice memory inv2 = _invoice(1_000_000, 2, block.timestamp + 1 days);
        _pay(id, inv1, _sign(inv1, MERCHANT_KEY));
        _pay(id, inv2, _sign(inv2, MERCHANT_KEY));
        assertEq(pay.getSession(id).spent, 3_500_000);
        assertEq(token.balanceOf(merchant), 3_500_000);
    }

    function testAnyMerchantSession() public {
        vm.prank(payer);
        uint256 id = pay.createSession(agent, address(0), CAP_TOTAL, CAP_EACH, block.timestamp + 7 days);
        AgentPay.Invoice memory inv = _invoice(1_000_000, 1, block.timestamp + 1 days);
        _pay(id, inv, _sign(inv, MERCHANT_KEY));
        assertTrue(pay.getPayment(inv.invoiceId).paid);
    }

    // ------------------------------------------------------------ failure modes
    function testPayTwiceReverts() public {
        uint256 id = _session();
        AgentPay.Invoice memory inv = _invoice(2_500_000, 1, block.timestamp + 1 days);
        bytes memory sig = _sign(inv, MERCHANT_KEY);
        _pay(id, inv, sig);
        vm.prank(agent);
        vm.expectRevert(AgentPay.AlreadyPaid.selector);
        pay.payInvoice(id, inv, sig);
    }

    function testOverPerPaymentCapReverts() public {
        uint256 id = _session();
        AgentPay.Invoice memory inv = _invoice(6_000_000, 1, block.timestamp + 1 days);
        bytes memory sig = _sign(inv, MERCHANT_KEY);
        vm.prank(agent);
        vm.expectRevert(AgentPay.ExceedsPerPaymentCap.selector);
        pay.payInvoice(id, inv, sig);
    }

    function testOverTotalCapReverts() public {
        uint256 id = _session();
        AgentPay.Invoice memory inv1 = _invoice(4_000_000, 1, block.timestamp + 1 days);
        AgentPay.Invoice memory inv2 = _invoice(4_000_000, 2, block.timestamp + 1 days);
        AgentPay.Invoice memory inv3 = _invoice(3_000_000, 3, block.timestamp + 1 days);
        _pay(id, inv1, _sign(inv1, MERCHANT_KEY));
        _pay(id, inv2, _sign(inv2, MERCHANT_KEY));
        bytes memory sig3 = _sign(inv3, MERCHANT_KEY);
        vm.prank(agent);
        vm.expectRevert(AgentPay.ExceedsTotalCap.selector);
        pay.payInvoice(id, inv3, sig3);
    }

    function testWrongAgentReverts() public {
        uint256 id = _session();
        AgentPay.Invoice memory inv = _invoice(1_000_000, 1, block.timestamp + 1 days);
        bytes memory sig = _sign(inv, MERCHANT_KEY);
        vm.prank(other);
        vm.expectRevert(AgentPay.NotSessionAgent.selector);
        pay.payInvoice(id, inv, sig);
    }

    function testWrongMerchantReverts() public {
        uint256 id = _session();
        // Invoice from a different merchant than the session allows.
        bytes32 invId = keccak256(abi.encode(other, payer, 1_000_000, block.timestamp + 1 days, 1));
        AgentPay.Invoice memory inv = AgentPay.Invoice({
            invoiceId: invId,
            merchant: other,
            payer: payer,
            amount: 1_000_000,
            expiresAt: block.timestamp + 1 days,
            nonce: 1
        });
        bytes memory sig = _sign(inv, OTHER_KEY);
        vm.prank(agent);
        vm.expectRevert(AgentPay.MerchantNotAllowed.selector);
        pay.payInvoice(id, inv, sig);
    }

    function testRevokedSessionReverts() public {
        uint256 id = _session();
        vm.prank(payer);
        pay.revokeSession(id);
        AgentPay.Invoice memory inv = _invoice(1_000_000, 1, block.timestamp + 1 days);
        bytes memory sig = _sign(inv, MERCHANT_KEY);
        vm.prank(agent);
        vm.expectRevert(AgentPay.SessionIsRevoked.selector);
        pay.payInvoice(id, inv, sig);
    }

    function testExpiredSessionReverts() public {
        uint256 id = _session();
        AgentPay.Invoice memory inv = _invoice(1_000_000, 1, block.timestamp + 1 days);
        bytes memory sig = _sign(inv, MERCHANT_KEY);
        vm.warp(block.timestamp + 8 days);
        vm.prank(agent);
        vm.expectRevert(AgentPay.SessionExpired.selector);
        pay.payInvoice(id, inv, sig);
    }

    function testExpiredInvoiceReverts() public {
        uint256 id = _session();
        AgentPay.Invoice memory inv = _invoice(1_000_000, 1, block.timestamp + 1 days);
        bytes memory sig = _sign(inv, MERCHANT_KEY);
        vm.warp(block.timestamp + 2 days);
        vm.prank(agent);
        vm.expectRevert(AgentPay.InvoiceExpired.selector);
        pay.payInvoice(id, inv, sig);
    }

    function testTamperedAmountRevertsBadSignature() public {
        uint256 id = _session();
        // Merchant signed 2.5; attacker submits 2.6 with a recomputed id.
        AgentPay.Invoice memory signed = _invoice(2_500_000, 1, block.timestamp + 1 days);
        bytes memory sig = _sign(signed, MERCHANT_KEY);
        AgentPay.Invoice memory tampered = _invoice(2_600_000, 1, block.timestamp + 1 days);
        vm.prank(agent);
        vm.expectRevert(AgentPay.BadSignature.selector);
        pay.payInvoice(id, tampered, sig);
    }

    function testStaleInvoiceIdReverts() public {
        uint256 id = _session();
        AgentPay.Invoice memory inv = _invoice(2_500_000, 1, block.timestamp + 1 days);
        bytes memory sig = _sign(inv, MERCHANT_KEY);
        inv.amount = 2_600_000; // id no longer matches the fields
        vm.prank(agent);
        vm.expectRevert(AgentPay.BadInvoiceId.selector);
        pay.payInvoice(id, inv, sig);
    }

    function testWrongSignerReverts() public {
        uint256 id = _session();
        AgentPay.Invoice memory inv = _invoice(1_000_000, 1, block.timestamp + 1 days);
        bytes memory sig = _sign(inv, OTHER_KEY);
        vm.prank(agent);
        vm.expectRevert(AgentPay.BadSignature.selector);
        pay.payInvoice(id, inv, sig);
    }

    function testInsufficientAllowanceReverts() public {
        uint256 id = _session();
        vm.prank(payer);
        token.approve(address(pay), 1_000_000);
        AgentPay.Invoice memory inv = _invoice(2_500_000, 1, block.timestamp + 1 days);
        bytes memory sig = _sign(inv, MERCHANT_KEY);
        vm.prank(agent);
        vm.expectRevert("allowance");
        pay.payInvoice(id, inv, sig);
    }

    function testInvoiceIdBinding() public {
        AgentPay.Invoice memory inv = _invoice(2_500_000, 7, block.timestamp + 1 days);
        assertEq(pay.invoiceIdOf(inv), keccak256(abi.encode(merchant, payer, 2_500_000, block.timestamp + 1 days, 7)));
    }
}
