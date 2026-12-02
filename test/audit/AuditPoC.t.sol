// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Test.sol";
import "../../src/AgentPay.sol";
import "../MockUSD8.sol";

/// @notice Malicious-token mocks for audit findings A-05/A-06/A-07.
contract FeeToken {
    string public name = "FeeToken";
    string public symbol = "FEE";
    uint8 public decimals = 6;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;
    uint256 public totalSupply;
    uint256 public constant FEE_BPS = 100; // 1% fee, kept by the token (burned here)

    function mint(address to, uint256 amount) external {
        balanceOf[to] += amount;
        totalSupply += amount;
    }
    function approve(address spender, uint256 amount) external returns (bool) {
        allowance[msg.sender][spender] = amount;
        return true;
    }
    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        require(balanceOf[from] >= amount, "insufficient");
        require(allowance[from][msg.sender] >= amount, "allowance");
        allowance[from][msg.sender] -= amount;
        balanceOf[from] -= amount;
        uint256 fee = (amount * FEE_BPS) / 10000;
        balanceOf[to] += amount - fee; // fee is burned, merchant is short
        return true;
    }
}

/// @notice USDT-style token: transferFrom moves funds but returns NO data.
contract NoReturnToken {
    string public name = "NoReturn";
    string public symbol = "NRT";
    uint8 public decimals = 6;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;
    uint256 public totalSupply;

    function mint(address to, uint256 amount) external {
        balanceOf[to] += amount;
        totalSupply += amount;
    }
    function approve(address spender, uint256 amount) external returns (bool) {
        allowance[msg.sender][spender] = amount;
        return true;
    }
    // NOTE: no `returns (bool)` — same selector as ERC-20 transferFrom.
    function transferFrom(address from, address to, uint256 amount) external {
        require(balanceOf[from] >= amount, "insufficient");
        require(allowance[from][msg.sender] >= amount, "allowance");
        allowance[from][msg.sender] -= amount;
        balanceOf[from] -= amount;
        balanceOf[to] += amount;
    }
}

/// @notice Token that tries to re-enter AgentPay.payInvoice mid-transfer.
/// The re-entrant call comes from the TOKEN, so it can never be the session
/// agent — the audit question is whether the attempt can move funds or
/// corrupt accounting. (Answer, proven below: it cannot; it only reverts.)
contract ReentrantToken {
    string public name = "Reentrant";
    string public symbol = "RE";
    uint8 public decimals = 6;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;
    uint256 public totalSupply;

    AgentPay public pay;
    bool public armed;
    uint256 public reenterSession;
    AgentPay.Invoice public reenterInv;
    bytes public reenterSig;

    function mint(address to, uint256 amount) external {
        balanceOf[to] += amount;
        totalSupply += amount;
    }
    function approve(address spender, uint256 amount) external returns (bool) {
        allowance[msg.sender][spender] = amount;
        return true;
    }
    function arm(AgentPay _pay, uint256 sessionId, AgentPay.Invoice memory inv, bytes memory sig) external {
        pay = _pay;
        reenterSession = sessionId;
        reenterInv = inv;
        reenterSig = sig;
        armed = true;
    }
    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        require(balanceOf[from] >= amount, "insufficient");
        require(allowance[from][msg.sender] >= amount, "allowance");
        allowance[from][msg.sender] -= amount;
        balanceOf[from] -= amount;
        balanceOf[to] += amount;
        if (armed) {
            armed = false;
            pay.payInvoice(reenterSession, reenterInv, reenterSig);
        }
        return true;
    }
}

/// @notice Audit PoCs for AgentPay. Run: forge test --match-path test/audit/AuditPoC.t.sol -vv
/// Each test is tagged with its finding id. Tests that PASS prove a real issue
/// (the attack/failure works) or prove a defense holds (the attack fails).
contract AuditPoC is Test {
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

    uint256 internal constant CAP_TOTAL = 10_000_000;
    uint256 internal constant CAP_EACH = 5_000_000;

    function setUp() public {
        payer = vm.addr(PAYER_KEY);
        agent = vm.addr(AGENT_KEY);
        merchant = vm.addr(MERCHANT_KEY);
        other = vm.addr(OTHER_KEY);
        token = new MockUSD8();
        pay = new AgentPay(address(token));
        token.mint(payer, 1_000_000_000);
        vm.prank(payer);
        token.approve(address(pay), 1_000_000_000);
    }

    // ------------------------------------------------------------ helpers
    function _inv(address m, address p, uint256 amount, uint256 nonce, uint256 expiresAt)
        internal pure returns (AgentPay.Invoice memory)
    {
        bytes32 id = keccak256(abi.encode(m, p, amount, expiresAt, nonce));
        return AgentPay.Invoice({invoiceId: id, merchant: m, payer: p, amount: amount, expiresAt: expiresAt, nonce: nonce});
    }
    function _sign(AgentPay.Invoice memory inv, uint256 key) internal view returns (bytes memory) {
        bytes32 structHash = keccak256(
            abi.encode(pay.INVOICE_TYPEHASH(), inv.invoiceId, inv.merchant, inv.payer, inv.amount, inv.expiresAt, inv.nonce)
        );
        bytes32 digest = keccak256(abi.encodePacked("\x19\x01", pay.domainSeparator(), structHash));
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(key, digest);
        return abi.encodePacked(r, s, v);
    }
    function _session(address m) internal returns (uint256 id) {
        vm.prank(payer);
        id = pay.createSession(agent, m, CAP_TOTAL, CAP_EACH, block.timestamp + 7 days);
    }
    function _pay(uint256 id, AgentPay.Invoice memory inv, bytes memory sig) internal {
        vm.prank(agent);
        pay.payInvoice(id, inv, sig);
    }

    // ============================================================ A-01 [Low]
    /// @notice REGRESSION (fix for A-01, applied 2 Dec 2026): in an
    /// any-merchant session, an invoice with merchant = address(0) and a
    /// garbage signature (r=0,s=0,v=27) MUST now revert ZeroMerchant. Before
    /// the fix this test proved the bypass (payer funds burned to
    /// address(0)); after the fix the contract rejects the invoice before
    /// any transfer. See AUDIT.md A-01.
    function testAudit_A01_ZeroAddressMerchantBypassReverts() public {
        uint256 id = _session(address(0)); // any-merchant session
        AgentPay.Invoice memory inv = _inv(address(0), payer, 1_000_000, 1, block.timestamp + 1 days);
        bytes memory garbageSig = abi.encodePacked(bytes32(0), bytes32(0), uint8(27));

        uint256 payerBefore = token.balanceOf(payer);
        vm.prank(agent);
        vm.expectRevert(AgentPay.ZeroMerchant.selector);
        pay.payInvoice(id, inv, garbageSig);

        assertFalse(pay.getPayment(inv.invoiceId).paid);
        assertEq(token.balanceOf(payer), payerBefore);
        assertEq(token.balanceOf(address(0)), 0); // nothing burned
        assertEq(pay.getSession(id).spent, 0);
    }

    /// @notice The same zero-merchant invoice against a merchant-restricted
    /// session is also rejected — now by the ZeroMerchant guard, which runs
    /// before the MerchantNotAllowed check.
    function testAudit_A01_BlockedWhenMerchantRestricted() public {
        uint256 id = _session(merchant);
        AgentPay.Invoice memory inv = _inv(address(0), payer, 1_000_000, 1, block.timestamp + 1 days);
        bytes memory garbageSig = abi.encodePacked(bytes32(0), bytes32(0), uint8(27));
        vm.prank(agent);
        vm.expectRevert(AgentPay.ZeroMerchant.selector);
        pay.payInvoice(id, inv, garbageSig);
    }

    // ============================================================ A-02 [Low]
    /// @notice REAL (design property): in an any-merchant session a compromised
    /// agent key can self-deal — the agent signs an invoice naming ITSELF as
    /// merchant and pays it. No merchant key is needed. Bounded by the session
    /// caps. In a merchant-restricted session this is impossible.
    function testAudit_A02_AgentSelfDealsInAnyMerchantSession() public {
        uint256 id = _session(address(0)); // any-merchant session
        AgentPay.Invoice memory inv = _inv(agent, payer, 1_000_000, 1, block.timestamp + 1 days);
        bytes memory sig = _sign(inv, AGENT_KEY); // agent signs as its own merchant
        uint256 agentBefore = token.balanceOf(agent);
        _pay(id, inv, sig);
        assertEq(token.balanceOf(agent), agentBefore + 1_000_000);
        assertTrue(pay.getPayment(inv.invoiceId).paid);
    }

    /// @notice Falsification: self-dealing is blocked in a restricted session.
    function testAudit_A02_SelfDealBlockedWhenRestricted() public {
        uint256 id = _session(merchant);
        AgentPay.Invoice memory inv = _inv(agent, payer, 1_000_000, 1, block.timestamp + 1 days);
        bytes memory sig = _sign(inv, AGENT_KEY);
        vm.prank(agent);
        vm.expectRevert(AgentPay.MerchantNotAllowed.selector);
        pay.payInvoice(id, inv, sig);
    }

    // ============================================================ A-03 [Low]
    /// @notice REAL (inherent): revocation only blocks payments mined AFTER it.
    /// A payInvoice mined in the same block BEFORE the revoke succeeds, even
    /// if the payer broadcast the revoke first. Caps bound the loss, and the
    /// agent could already have spent up to the caps before revoking — so the
    /// marginal risk is small, but the ordering window is real.
    function testAudit_A03_RevokeOrderingWindow() public {
        uint256 id = _session(merchant);
        AgentPay.Invoice memory inv1 = _inv(merchant, payer, 1_000_000, 1, block.timestamp + 1 days);
        AgentPay.Invoice memory inv2 = _inv(merchant, payer, 1_000_000, 2, block.timestamp + 1 days);
        // Payment mined BEFORE the revoke lands: succeeds.
        _pay(id, inv1, _sign(inv1, MERCHANT_KEY));
        // Payer revokes.
        vm.prank(payer);
        pay.revokeSession(id);
        // Payment mined AFTER the revoke: blocked.
        // (Signature computed BEFORE expectRevert: _sign makes view calls
        // that would otherwise consume the prank / revert expectation.)
        bytes memory sig2 = _sign(inv2, MERCHANT_KEY);
        vm.prank(agent);
        vm.expectRevert(AgentPay.SessionIsRevoked.selector);
        pay.payInvoice(id, inv2, sig2);
        assertEq(pay.getSession(id).spent, 1_000_000);
    }

    // ============================================================ A-04 [Info]
    /// @notice REGRESSION (fix for A-04, applied 2 Dec 2026): a zero-amount
    /// invoice must now revert ZeroAmount instead of marking the invoiceId
    /// paid. Before the fix this test proved the invoice was payable (no funds
    /// moved, but the id was burned). See AUDIT.md A-04.
    function testAudit_A04_ZeroAmountInvoiceReverts() public {
        uint256 id = _session(merchant);
        AgentPay.Invoice memory inv = _inv(merchant, payer, 0, 1, block.timestamp + 1 days);
        bytes memory sig = _sign(inv, MERCHANT_KEY);
        vm.prank(agent);
        vm.expectRevert(AgentPay.ZeroAmount.selector);
        pay.payInvoice(id, inv, sig);
        assertFalse(pay.getPayment(inv.invoiceId).paid);
        assertEq(pay.getSession(id).spent, 0);
        assertEq(token.balanceOf(merchant), 0);
    }

    /// @notice The agent script does not verify the signature / payer /
    /// merchant off-chain before submitting, so a bad invoice costs the agent
    /// gas on a reverting tx. The contract is the enforcement layer and it
    /// holds — here the agent submits an invoice for the WRONG payer and the
    /// contract rejects it. Measured gas quantifies the griefing cost.
    function testAudit_A04_BadInvoiceCostsAgentGas() public {
        uint256 id = _session(merchant);
        AgentPay.Invoice memory inv = _inv(merchant, other, 1_000_000, 1, block.timestamp + 1 days);
        bytes memory sig = _sign(inv, MERCHANT_KEY);
        uint256 gasBefore = gasleft();
        vm.prank(agent);
        vm.expectRevert(AgentPay.NotSessionPayer.selector);
        pay.payInvoice(id, inv, sig);
        emit log_named_uint("gas burned by one reverted payInvoice", gasBefore - gasleft());
        assertEq(pay.getSession(id).spent, 0);
    }

    // ============================================================ A-09 [Info]
    /// @notice REGRESSION (fix for A-09, applied 2 Dec 2026): the InvoicePaid
    /// event now carries the sessionId (indexed), so a receipt can be tied to
    /// its session from the event alone. Find the event in the recorded logs
    /// (the token's Transfer log comes first) and assert its topics.
    function testAudit_A09_InvoicePaidCarriesSessionId() public {
        uint256 id = _session(merchant);
        AgentPay.Invoice memory inv = _inv(merchant, payer, 1_000_000, 1, block.timestamp + 1 days);
        bytes memory sig = _sign(inv, MERCHANT_KEY);
        vm.recordLogs();
        _pay(id, inv, sig);
        Vm.Log[] memory logs = vm.getRecordedLogs();
        bytes32 invoicePaidSig = keccak256("InvoicePaid(bytes32,uint256,address,address,address,uint256)");
        bool found;
        for (uint256 i = 0; i < logs.length; i++) {
            if (logs[i].topics[0] == invoicePaidSig) {
                found = true;
                // topics: [sig, invoiceId, sessionId, payer]; data: (merchant, agent, amount)
                assertEq(logs[i].topics[1], inv.invoiceId);
                assertEq(logs[i].topics[2], bytes32(id));
                assertEq(logs[i].topics[3], bytes32(uint256(uint160(payer))));
                (address logMerchant, address logAgent, uint256 logAmount) =
                    abi.decode(logs[i].data, (address, address, uint256));
                assertEq(logMerchant, merchant);
                assertEq(logAgent, agent);
                assertEq(logAmount, 1_000_000);
            }
        }
        assertTrue(found, "InvoicePaid event not emitted");
    }

    // ============================================== Falsifications (defenses hold)
    /// @notice High-s (malleable) signatures are rejected by the low-s rule.
    function testAudit_F01_HighSSignatureRejected() public {
        uint256 id = _session(merchant);
        AgentPay.Invoice memory inv = _inv(merchant, payer, 1_000_000, 1, block.timestamp + 1 days);
        bytes32 structHash = keccak256(
            abi.encode(pay.INVOICE_TYPEHASH(), inv.invoiceId, inv.merchant, inv.payer, inv.amount, inv.expiresAt, inv.nonce)
        );
        bytes32 digest = keccak256(abi.encodePacked("\x19\x01", pay.domainSeparator(), structHash));
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(MERCHANT_KEY, digest);
        // Flip s to its malleable twin: n - s (high-s).
        uint256 n = 0xFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEBAAEDCE6AF48A03BBFD25E8CD0364141;
        bytes memory malleable = abi.encodePacked(r, bytes32(n - uint256(s)), v);
        vm.prank(agent);
        vm.expectRevert(AgentPay.BadSignature.selector);
        pay.payInvoice(id, inv, malleable);
    }

    /// @notice Non-standard v (31) is rejected.
    function testAudit_F02_WrongVRejected() public {
        uint256 id = _session(merchant);
        AgentPay.Invoice memory inv = _inv(merchant, payer, 1_000_000, 1, block.timestamp + 1 days);
        bytes memory sig = _sign(inv, MERCHANT_KEY);
        bytes32 r;
        bytes32 s;
        assembly {
            r := mload(add(sig, 32))
            s := mload(add(sig, 64))
        }
        bytes memory badV = abi.encodePacked(r, s, uint8(31));
        vm.prank(agent);
        vm.expectRevert(AgentPay.BadSignature.selector);
        pay.payInvoice(id, inv, badV);
    }

    /// @notice A signature made for a DIFFERENT chainId does not validate —
    /// the EIP-712 domain binds chainId, so cross-chain replay fails.
    function testAudit_F03_CrossChainSignatureRejected() public {
        uint256 id = _session(merchant);
        AgentPay.Invoice memory inv = _inv(merchant, payer, 1_000_000, 1, block.timestamp + 1 days);
        bytes32 domainTypehash = keccak256("EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)");
        bytes32 foreignDomain = keccak256(
            abi.encode(domainTypehash, keccak256("AgentPay"), keccak256("1"), uint256(1), address(pay))
        );
        bytes32 structHash = keccak256(
            abi.encode(pay.INVOICE_TYPEHASH(), inv.invoiceId, inv.merchant, inv.payer, inv.amount, inv.expiresAt, inv.nonce)
        );
        bytes32 foreignDigest = keccak256(abi.encodePacked("\x19\x01", foreignDomain, structHash));
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(MERCHANT_KEY, foreignDigest);
        vm.prank(agent);
        vm.expectRevert(AgentPay.BadSignature.selector);
        pay.payInvoice(id, inv, abi.encodePacked(r, s, v));
    }

    /// @notice The same invoiceId cannot be paid twice even across two
    /// different sessions — the payment registry is global, not per-session.
    function testAudit_F04_SameInvoiceAcrossSessions() public {
        uint256 idA = _session(merchant);
        uint256 idB = _session(merchant);
        AgentPay.Invoice memory inv = _inv(merchant, payer, 1_000_000, 1, block.timestamp + 1 days);
        bytes memory sig = _sign(inv, MERCHANT_KEY);
        _pay(idA, inv, sig);
        vm.prank(agent);
        vm.expectRevert(AgentPay.AlreadyPaid.selector);
        pay.payInvoice(idB, inv, sig);
    }

    /// @notice Boundary: paying at exactly the session expiry second succeeds;
    /// one second later it reverts SessionExpired.
    function testAudit_F05_SessionExpiryBoundary() public {
        vm.warp(100);
        vm.prank(payer);
        uint256 id = pay.createSession(agent, merchant, CAP_TOTAL, CAP_EACH, 1000);
        AgentPay.Invoice memory inv = _inv(merchant, payer, 1_000_000, 1, 2000);
        bytes memory sig = _sign(inv, MERCHANT_KEY);
        vm.warp(1000);
        _pay(id, inv, sig); // exactly at expiry: allowed
        assertEq(pay.getSession(id).spent, 1_000_000);

        vm.prank(payer);
        uint256 id2 = pay.createSession(agent, merchant, CAP_TOTAL, CAP_EACH, 2000);
        AgentPay.Invoice memory inv2 = _inv(merchant, payer, 1_000_000, 2, 3000);
        bytes memory sig2 = _sign(inv2, MERCHANT_KEY);
        vm.warp(2001);
        vm.prank(agent);
        vm.expectRevert(AgentPay.SessionExpired.selector);
        pay.payInvoice(id2, inv2, sig2);
    }

    /// @notice Boundary: paying at exactly the invoice expiry second succeeds;
    /// one second later it reverts InvoiceExpired.
    function testAudit_F06_InvoiceExpiryBoundary() public {
        vm.warp(100);
        uint256 id = _session(merchant);
        AgentPay.Invoice memory inv = _inv(merchant, payer, 1_000_000, 1, 1000);
        bytes memory sig = _sign(inv, MERCHANT_KEY);
        vm.warp(1000);
        _pay(id, inv, sig); // exactly at expiry: allowed

        AgentPay.Invoice memory inv2 = _inv(merchant, payer, 1_000_000, 2, 1000);
        bytes memory sig2 = _sign(inv2, MERCHANT_KEY);
        vm.warp(1001);
        vm.prank(agent);
        vm.expectRevert(AgentPay.InvoiceExpired.selector);
        pay.payInvoice(id, inv2, sig2);
    }

    /// @notice A malicious token that re-enters payInvoice mid-transfer with
    /// the SAME invoice cannot double-pay: the re-entrant call comes from the
    /// token, not the session agent, so it fails at the agent check — before
    /// it can even reach the AlreadyPaid guard — and the whole payment fails
    /// safely with nothing moved. (The agent-only check, not just CEI, is
    /// what stops cross-contract re-entrancy here.)
    function testAudit_F07_ReentrancySameInvoiceFails() public {
        ReentrantToken rtoken = new ReentrantToken();
        AgentPay rpay = new AgentPay(address(rtoken));
        rtoken.mint(payer, 1_000_000_000);
        vm.prank(payer);
        rtoken.approve(address(rpay), 1_000_000_000);
        vm.prank(payer);
        uint256 id = rpay.createSession(agent, merchant, CAP_TOTAL, CAP_EACH, block.timestamp + 7 days);
        AgentPay.Invoice memory inv = _inv(merchant, payer, 2_500_000, 1, block.timestamp + 1 days);
        // NOTE: _sign uses `pay`'s domain separator; rpay is a different
        // contract, so sign against rpay's domain instead.
        bytes32 structHash = keccak256(
            abi.encode(rpay.INVOICE_TYPEHASH(), inv.invoiceId, inv.merchant, inv.payer, inv.amount, inv.expiresAt, inv.nonce)
        );
        bytes32 digest = keccak256(abi.encodePacked("\x19\x01", rpay.domainSeparator(), structHash));
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(MERCHANT_KEY, digest);
        bytes memory sig = abi.encodePacked(r, s, v);
        rtoken.arm(rpay, id, inv, sig);

        vm.prank(agent);
        vm.expectRevert(AgentPay.NotSessionAgent.selector);
        rpay.payInvoice(id, inv, sig);
        assertFalse(rpay.getPayment(inv.invoiceId).paid);
        assertEq(rtoken.balanceOf(payer), 1_000_000_000); // nothing moved
    }

    /// @notice A malicious token that re-enters with a DIFFERENT valid invoice
    /// cannot break accounting either: the re-entrant call comes from the
    /// token, not the session agent, so it reverts NotSessionAgent and the
    /// whole payment fails safely. Worst case is a DoS, not a theft.
    function testAudit_F08_ReentrancyDifferentInvoiceFails() public {
        ReentrantToken rtoken = new ReentrantToken();
        AgentPay rpay = new AgentPay(address(rtoken));
        rtoken.mint(payer, 1_000_000_000);
        vm.prank(payer);
        rtoken.approve(address(rpay), 1_000_000_000);
        vm.prank(payer);
        uint256 id = rpay.createSession(agent, merchant, CAP_TOTAL, CAP_EACH, block.timestamp + 7 days);
        AgentPay.Invoice memory inv1 = _inv(merchant, payer, 2_500_000, 1, block.timestamp + 1 days);
        AgentPay.Invoice memory inv2 = _inv(merchant, payer, 2_500_000, 2, block.timestamp + 1 days);
        bytes memory sig1 = _signFor(rpay, inv1, MERCHANT_KEY);
        bytes memory sig2 = _signFor(rpay, inv2, MERCHANT_KEY);
        rtoken.arm(rpay, id, inv2, sig2);

        vm.prank(agent);
        vm.expectRevert(AgentPay.NotSessionAgent.selector);
        rpay.payInvoice(id, inv1, sig1);
        assertFalse(rpay.getPayment(inv1.invoiceId).paid);
        assertFalse(rpay.getPayment(inv2.invoiceId).paid);
        assertEq(rpay.getSession(id).spent, 0);
    }

    function _signFor(AgentPay target, AgentPay.Invoice memory inv, uint256 key) internal view returns (bytes memory) {
        bytes32 structHash = keccak256(
            abi.encode(target.INVOICE_TYPEHASH(), inv.invoiceId, inv.merchant, inv.payer, inv.amount, inv.expiresAt, inv.nonce)
        );
        bytes32 digest = keccak256(abi.encodePacked("\x19\x01", target.domainSeparator(), structHash));
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(key, digest);
        return abi.encodePacked(r, s, v);
    }

    /// @notice A 1% fee-on-transfer token breaks the receipt: the merchant
    /// receives 2,475,000 for a 2,500,000 invoice while `spent` and the
    /// Payment record claim 2,500,000. Informational for tUSD8 (fork test
    /// proves exact transfer), a real assumption for any other token.
    function testAudit_A05_FeeTokenAccountingGap() public {
        FeeToken ftoken = new FeeToken();
        AgentPay fpay = new AgentPay(address(ftoken));
        ftoken.mint(payer, 1_000_000_000);
        vm.prank(payer);
        ftoken.approve(address(fpay), 1_000_000_000);
        vm.prank(payer);
        uint256 id = fpay.createSession(agent, merchant, CAP_TOTAL, CAP_EACH, block.timestamp + 7 days);
        AgentPay.Invoice memory inv = _inv(merchant, payer, 2_500_000, 1, block.timestamp + 1 days);
        bytes memory sig = _signFor(fpay, inv, MERCHANT_KEY);
        vm.prank(agent);
        fpay.payInvoice(id, inv, sig);
        assertEq(ftoken.balanceOf(merchant), 2_475_000); // short 25,000 (1%)
        assertEq(fpay.getSession(id).spent, 2_500_000); // records the full amount
        assertEq(fpay.getPayment(inv.invoiceId).amount, 2_500_000);
    }

    /// @notice A USDT-style token whose transferFrom returns no data makes
    /// every payInvoice revert at the ABI decode — the contract requires a
    /// bool-returning token. tUSD8 returns bool (fork-proven); any redeploy
    /// against a different token must re-check this.
    function testAudit_A06_NoReturnTokenBreaksPay() public {
        NoReturnToken ntoken = new NoReturnToken();
        AgentPay npay = new AgentPay(address(ntoken));
        ntoken.mint(payer, 1_000_000_000);
        vm.prank(payer);
        ntoken.approve(address(npay), 1_000_000_000);
        vm.prank(payer);
        uint256 id = npay.createSession(agent, merchant, CAP_TOTAL, CAP_EACH, block.timestamp + 7 days);
        AgentPay.Invoice memory inv = _inv(merchant, payer, 1_000_000, 1, block.timestamp + 1 days);
        bytes memory sig = _signFor(npay, inv, MERCHANT_KEY);
        vm.prank(agent);
        vm.expectRevert();
        npay.payInvoice(id, inv, sig);
        assertFalse(npay.getPayment(inv.invoiceId).paid);
    }
}
