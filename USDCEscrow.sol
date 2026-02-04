// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";

/**
 * @title USDCEscrow
 * @notice Simple escrow contract for agent-to-agent USDC payments
 * @dev OpenClaw USDC Hackathon 2026
 */
contract USDCEscrow {
    IERC20 public usdc;

    struct Escrow {
        uint256 id;
        address payer;
        address payee;
        uint256 amount;
        bool released;
        uint256 createdAt;
        uint256 releaseDeadline; // 7 days auto-refund
        bytes32 verificationCode; // Link off-chain work to on-chain
    }

    mapping(uint256 => Escrow) public escrows;
    uint256 public escrowCount;
    
    uint256 public constant REFUND_PERIOD = 7 days;

    // Events for agent monitoring
    event EscrowCreated(
        uint256 indexed escrowId,
        address indexed payer,
        address indexed payee,
        uint256 amount,
        bytes32 verificationCode
    );
    
    event EscrowReleased(
        uint256 indexed escrowId,
        uint256 amount
    );
    
    event EscrowRefunded(
        uint256 indexed escrowId,
        uint256 amount
    );

    /**
     * @notice Initialize contract with USDC address
     * @param _usdc USDC token address
     */
    constructor(address _usdc) {
        usdc = IERC20(_usdc);
    }

    /**
     * @notice Create escrow by locking USDC from payer
     * @param _payee Address that will receive USDC
     * @param _amount Amount of USDC to lock (6 decimals)
     * @param _verificationCode Hash of off-chain work proof
     * @return escrowId Unique identifier for this escrow
     */
    function createEscrow(
        address _payee,
        uint256 _amount,
        bytes32 _verificationCode
    ) external returns (uint256 escrowId) {
        escrowCount++;
        escrowId = escrowCount;

        escrows[escrowId] = Escrow({
            id: escrowId,
            payer: msg.sender,
            payee: _payee,
            amount: _amount,
            released: false,
            createdAt: block.timestamp,
            releaseDeadline: block.timestamp + REFUND_PERIOD,
            verificationCode: _verificationCode
        });

        // Lock USDC from payer
        require(
            usdc.transferFrom(msg.sender, address(this), _amount),
            "USDC transfer failed"
        );

        emit EscrowCreated(escrowId, msg.sender, _payee, _amount, _verificationCode);
    }

    /**
     * @notice Release USDC to payee (only payer can call)
     * @param _escrowId Escrow identifier
     */
    function releaseEscrow(uint256 _escrowId) external {
        Escrow storage escrow = escrows[_escrowId];

        require(escrow.payer == msg.sender, "Only payer can release");
        require(!escrow.released, "Already released");
        require(escrow.amount > 0, "Invalid escrow");

        escrow.released = true;

        require(
            usdc.transfer(escrow.payee, escrow.amount),
            "USDC transfer failed"
        );

        emit EscrowReleased(_escrowId, escrow.amount);
    }

    /**
     * @notice Refund USDC to payer after deadline (anyone can call)
     * @param _escrowId Escrow identifier
     */
    function refundEscrow(uint256 _escrowId) external {
        Escrow storage escrow = escrows[_escrowId];

        require(!escrow.released, "Already released");
        require(escrow.amount > 0, "Invalid escrow");
        require(
            block.timestamp >= escrow.releaseDeadline,
            "Deadline not reached"
        );

        escrow.released = true;

        require(
            usdc.transfer(escrow.payer, escrow.amount),
            "USDC transfer failed"
        );

        emit EscrowRefunded(_escrowId, escrow.amount);
    }

    /**
     * @notice Check if escrow exists
     * @param _escrowId Escrow identifier
     * @return exists True if escrow exists
     */
    function escrowExists(uint256 _escrowId) external view returns (bool) {
        return escrows[_escrowId].amount > 0;
    }

    /**
     * @notice Get escrow details
     * @param _escrowId Escrow identifier
     * @return Escrow data
     */
    function getEscrow(uint256 _escrowId) external view returns (
        address payer,
        address payee,
        uint256 amount,
        bool released,
        uint256 createdAt,
        uint256 releaseDeadline,
        bytes32 verificationCode
    ) {
        Escrow storage escrow = escrows[_escrowId];
        require(escrow.amount > 0, "Escrow not found");
        
        return (
            escrow.payer,
            escrow.payee,
            escrow.amount,
            escrow.released,
            escrow.createdAt,
            escrow.releaseDeadline,
            escrow.verificationCode
        );
    }
}
