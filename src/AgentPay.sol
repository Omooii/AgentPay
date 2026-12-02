// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title AgentPay — scoped, revocable invoice payments for AI agents
/// @notice A user creates an on-chain session that authorizes ONE agent to pay
///         invoices in tUSD8, inside a total cap, a per-payment cap, an expiry,
///         and optionally for a single merchant. The agent never holds funds and
///         never holds the user's key: money stays in the user's wallet and is
///         pulled via ERC-20 allowance only when every session rule holds.
/// @notice Invoices are merchant-signed EIP-712 quotes. The quote binds
///         (invoiceId, merchant, payer, amount, expiresAt, nonce), so a tampered
///         amount breaks the signature and an invoice can be paid exactly once.
/// @notice This fixes, at the root, the flaw documented in the Aevum starter
///         kit where anyone can mark any Checkout order paid with any amount:
///         here a payment succeeds only for the exact signed amount, to the
///         signed merchant, from the session's payer, inside the session caps.
/// @dev Written from scratch for the Aevum Builder Challenge #1. No template
///      code is used. EVM: Shanghai (no Cancun opcodes). Chain: Aevum testnet.
interface IERC20 {
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
    function allowance(address owner, address spender) external view returns (uint256);
    function balanceOf(address account) external view returns (uint256);
}

contract AgentPay {
    // ---------------------------------------------------------------- errors
    error ZeroAgent();
    error ZeroCap();
    error PerPaymentCapExceedsTotal();
    error ExpiredSession();
    error SessionNotFound();
    error NotSessionPayer();
    error NotSessionAgent();
    error SessionIsRevoked();
    error SessionExpired();
    error MerchantNotAllowed();
    error ExceedsPerPaymentCap();
    error ExceedsTotalCap();
    error InvoiceExpired();
    error AlreadyPaid();
    error BadInvoiceId();
    error BadSignature();
    error TransferFailed();
    error ZeroMerchant(); // A-01 audit fix: reject invoices naming address(0) as merchant
    error ZeroAmount(); // A-04 audit fix: reject zero-amount invoices

    // ------------------------------------------------------------------ types
    struct Session {
        address payer;
        address agent;
        address merchant; // address(0) = any merchant allowed
        uint256 capTotal;
        uint256 capPerPayment;
        uint256 spent;
        uint256 expiresAt;
        bool revoked;
    }

    struct Invoice {
        bytes32 invoiceId;
        address merchant;
        address payer;
        uint256 amount;
        uint256 expiresAt;
        uint256 nonce;
    }

    struct Payment {
        bool paid;
        address payer;
        address merchant;
        address agent;
        uint256 amount;
        uint256 paidAt;
    }

    // ------------------------------------------------------------------ state
    IERC20 public immutable token;
    uint256 public sessionCounter;
    mapping(uint256 => Session) public sessions;
    mapping(bytes32 => Payment) public payments;

    bytes32 public constant INVOICE_TYPEHASH =
        keccak256("Invoice(bytes32 invoiceId,address merchant,address payer,uint256 amount,uint256 expiresAt,uint256 nonce)");
    bytes32 private constant EIP712_DOMAIN_TYPEHASH =
        keccak256("EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)");
    bytes32 private constant EIP712_NAME_HASH = keccak256("AgentPay");
    bytes32 private constant EIP712_VERSION_HASH = keccak256("1");

    // ------------------------------------------------------------------ events
    event SessionCreated(
        uint256 indexed sessionId,
        address indexed payer,
        address indexed agent,
        address merchant,
        uint256 capTotal,
        uint256 capPerPayment,
        uint256 expiresAt
    );
    event SessionRevoked(uint256 indexed sessionId, address indexed payer);
    event InvoicePaid(
        bytes32 indexed invoiceId,
        uint256 indexed sessionId,
        address indexed payer,
        address merchant,
        address agent,
        uint256 amount
    );

    // -------------------------------------------------------------- constructor
    constructor(address token_) {
        require(token_ != address(0), "Zero token");
        token = IERC20(token_);
    }

    // ---------------------------------------------------------------- sessions
    /// @notice Create a scoped session authorizing `agent` to pay invoices for
    ///         the caller, inside the given caps and before `expiresAt`.
    function createSession(
        address agent,
        address merchant,
        uint256 capTotal,
        uint256 capPerPayment,
        uint256 expiresAt
    ) external returns (uint256 sessionId) {
        if (agent == address(0)) revert ZeroAgent();
        if (capTotal == 0 || capPerPayment == 0) revert ZeroCap();
        if (capPerPayment > capTotal) revert PerPaymentCapExceedsTotal();
        if (expiresAt <= block.timestamp) revert ExpiredSession();

        sessionId = ++sessionCounter;
        sessions[sessionId] = Session({
            payer: msg.sender,
            agent: agent,
            merchant: merchant,
            capTotal: capTotal,
            capPerPayment: capPerPayment,
            spent: 0,
            expiresAt: expiresAt,
            revoked: false
        });
        emit SessionCreated(sessionId, msg.sender, agent, merchant, capTotal, capPerPayment, expiresAt);
    }

    /// @notice Revoke a session immediately. Only the session's payer can do this.
    function revokeSession(uint256 sessionId) external {
        Session storage s = sessions[sessionId];
        if (s.payer == address(0)) revert SessionNotFound();
        if (msg.sender != s.payer) revert NotSessionPayer();
        if (s.revoked) revert SessionIsRevoked();
        s.revoked = true;
        emit SessionRevoked(sessionId, msg.sender);
    }

    // ---------------------------------------------------------------- payments
    /// @notice Pay a merchant-signed invoice through a session. Only the
    ///         session's agent may call this, and only while every rule holds.
    ///         Zero-merchant and zero-amount invoices are rejected outright
    ///         (A-01/A-04 audit fixes): a garbage signature recovers to
    ///         address(0), which must never be an acceptable merchant.
    function payInvoice(uint256 sessionId, Invoice calldata inv, bytes calldata signature) external {
        Session storage s = sessions[sessionId];
        if (s.payer == address(0)) revert SessionNotFound();
        if (msg.sender != s.agent) revert NotSessionAgent();
        if (s.revoked) revert SessionIsRevoked();
        if (block.timestamp > s.expiresAt) revert SessionExpired();
        if (inv.payer != s.payer) revert NotSessionPayer();
        if (inv.merchant == address(0)) revert ZeroMerchant();
        if (inv.amount == 0) revert ZeroAmount();
        if (s.merchant != address(0) && inv.merchant != s.merchant) revert MerchantNotAllowed();
        if (inv.amount > s.capPerPayment) revert ExceedsPerPaymentCap();
        if (s.spent + inv.amount > s.capTotal) revert ExceedsTotalCap();
        if (block.timestamp > inv.expiresAt) revert InvoiceExpired();
        if (payments[inv.invoiceId].paid) revert AlreadyPaid();
        if (inv.invoiceId != invoiceIdOf(inv)) revert BadInvoiceId();
        if (_recoverSigner(inv, signature) != inv.merchant) revert BadSignature();

        s.spent += inv.amount;
        payments[inv.invoiceId] = Payment({
            paid: true,
            payer: inv.payer,
            merchant: inv.merchant,
            agent: msg.sender,
            amount: inv.amount,
            paidAt: block.timestamp
        });

        if (!token.transferFrom(inv.payer, inv.merchant, inv.amount)) revert TransferFailed();
        emit InvoicePaid(inv.invoiceId, sessionId, inv.payer, inv.merchant, msg.sender, inv.amount);
    }

    // -------------------------------------------------------------------- views
    /// @notice The invoice id for a quote: binds every field, so the id is
    ///         unguessable and any tampering changes it.
    function invoiceIdOf(Invoice calldata inv) public pure returns (bytes32) {
        return keccak256(abi.encode(inv.merchant, inv.payer, inv.amount, inv.expiresAt, inv.nonce));
    }

    function getSession(uint256 sessionId) external view returns (Session memory) {
        return sessions[sessionId];
    }

    function getPayment(bytes32 invoiceId) external view returns (Payment memory) {
        return payments[invoiceId];
    }

    function remainingCap(uint256 sessionId) external view returns (uint256) {
        Session storage s = sessions[sessionId];
        if (s.payer == address(0)) revert SessionNotFound();
        return s.capTotal - s.spent;
    }

    function domainSeparator() public view returns (bytes32) {
        return keccak256(
            abi.encode(
                EIP712_DOMAIN_TYPEHASH,
                EIP712_NAME_HASH,
                EIP712_VERSION_HASH,
                block.chainid,
                address(this)
            )
        );
    }

    // ------------------------------------------------------------------ helpers
    function _recoverSigner(Invoice calldata inv, bytes calldata signature) internal view returns (address) {
        if (signature.length != 65) return address(0);
        bytes32 structHash = keccak256(
            abi.encode(
                INVOICE_TYPEHASH,
                inv.invoiceId,
                inv.merchant,
                inv.payer,
                inv.amount,
                inv.expiresAt,
                inv.nonce
            )
        );
        bytes32 digest = keccak256(abi.encodePacked("\x19\x01", domainSeparator(), structHash));
        (bytes32 r, bytes32 s, uint8 v) = _split(signature);
        if (v != 27 && v != 28) return address(0);
        // Reject malleable signatures (low-s rule).
        if (uint256(s) > 0x7FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF5D576E7357A4501DDFE92F46681B20A0) {
            return address(0);
        }
        return ecrecover(digest, v, r, s);
    }

    function _split(bytes calldata sig) internal pure returns (bytes32 r, bytes32 s, uint8 v) {
        r = bytes32(sig[:32]);
        s = bytes32(sig[32:64]);
        v = uint8(sig[64]);
    }
}
