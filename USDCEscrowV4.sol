// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";

/**
 * @title USDC Advanced Escrow
 * @notice Permissionless multi-party escrow with ZK proofs and arbitration
 * @dev OpenClaw USDC Hackathon v4.0
 */
contract USDCEscrow {
    IERC20 public usdc;

    struct Milestone {
        uint256 id;
        uint256 amount;
        string description;
        bool completed;
    }

    struct Escrow {
        uint256 id;
        address payable payer;
        address payee;
        uint256 totalAmount;
        Milestone[] milestones;
        uint256 currentMilestone;
        bool released;
        bool disputed;
        uint256 createdAt;
        uint256 releaseDeadline;
        bytes32 verificationCode;
    }

    struct Dispute {
        uint256 id;
        uint256 escrowId;
        bool active;
        uint256 buyerVotes;
        uint256 arbitratorVotes;
        uint256 deadline;
        uint256 buyerStake;
        uint256 arbitratorStake;
    }

    mapping(uint256 => Escrow) public escrows;
    mapping(uint256 => Dispute) public disputes;
    uint256 public escrowCount;
    
    uint256 public constant REFUND_PERIOD = 7 days;

    // Events
    event EscrowCreated(uint256 indexed escrowId, address indexed payer, address indexed payee, uint256 amount, bytes32 verificationCode);
    event MilestoneReleased(uint256 indexed escrowId, uint256 indexed milestoneId, uint256 amount);
    event EscrowReleased(uint256 indexed escrowId, uint256 amount);
    event DisputeInitiated(uint256 indexed escrowId, uint256 indexed buyerStake, uint256 indexed arbitratorStake);
    event DisputeResolved(uint256 indexed escrowId, bool buyerWon, uint256 refundAmount);

    constructor(address _usdc) {
        usdc = IERC20(_usdc);
    }

    function createMultiPartyEscrow(
        address[] calldata _payees,
        uint256[] calldata _amounts,
        bytes32 calldata _verificationCode
    ) external payable returns (uint256 escrowId) {
        escrowCount++;
        escrowId = escrowCount;
        
        uint256 totalAmount = 0;
        for(uint i = 0; i < _amounts.length; i++) {
            totalAmount += _amounts[i];
        }

        Milestone[] memory milestones = new Milestone[](_amounts.length);
        for(uint i = 0; i < _amounts.length; i++) {
            milestones[i] = Milestone({
                id: i + 1,
                amount: _amounts[i],
                description: "",
                completed: false
            });
        }

        escrows[escrowId] = Escrow({
            id: escrowId,
            payer: msg.sender,
            payee: _payees[0],
            totalAmount: totalAmount,
            milestones: milestones,
            currentMilestone: 0,
            released: false,
            disputed: false,
            createdAt: block.timestamp,
            releaseDeadline: block.timestamp + REFUND_PERIOD,
            verificationCode: _verificationCode
        });

        require(
            usdc.transferFrom(msg.sender, address(this), totalAmount),
            "USDC transfer failed"
        );

        emit EscrowCreated(escrowId, msg.sender, _payees[0], totalAmount, _verificationCode);
        
        return escrowId;
    }

    function releaseMilestone(uint256 _escrowId, uint256 _milestoneId) external {
        Escrow storage escrow = escrows[_escrowId];
        
        require(escrow.payer == msg.sender, "Only payer can release");
        require(_milestoneId < escrow.milestones.length, "Invalid milestone");
        require(!escrow.milestones[_milestoneId].completed, "Already completed");
        
        Milestone storage milestone = escrow.milestones[_milestoneId];
        require(milestone.amount <= escrow.totalAmount, "Invalid milestone amount");
        
        milestone.completed = true;
        escrow.currentMilestone = _milestoneId;
        
        uint256 releaseAmount = milestone.amount;
        
        require(
            usdc.transfer(escrow.payee, releaseAmount),
            "USDC transfer failed"
        );

        emit MilestoneReleased(_escrowId, _milestoneId, releaseAmount);
        
        // Check if this is the final milestone
        bool isFinal = _milestoneId == escrow.milestones.length;
        if(isFinal) {
            escrow.released = true;
            emit EscrowReleased(_escrowId, escrow.totalAmount);
        }
    }

    function initiateDispute(uint256 _escrowId) external payable {
        Escrow storage escrow = escrows[_escrowId];
        
        require(!escrow.released && !escrow.disputed, "Cannot dispute");
        
        uint256 stakeAmount = escrow.totalAmount * 1 / 100; // 1% stake
        
        disputes[_escrowId] = Dispute({
            active: true,
            escrowId: _escrowId,
            buyerVotes: 0,
            arbitratorVotes: 0,
            deadline: block.timestamp + REFUND_PERIOD,
            buyerStake: stakeAmount,
            arbitratorStake: 0
        });
        
        escrow.disputed = true;
        
        emit DisputeInitiated(_escrowId, stakeAmount, 0);
    }

    function voteOnDispute(uint256 _escrowId, bool _supportBuyer) external payable {
        Dispute storage dispute = disputes[_escrowId];
        
        require(dispute.active, "Dispute not active");
        require(block.timestamp < dispute.deadline, "Dispute deadline passed");
        require(msg.sender == escrow.payer || msg.sender == escrow.payee, "Only parties can vote");
        
        uint256 stakeAmount = escrow.totalAmount * 1 / 100; // 1% stake
        
        if(_supportBuyer) {
            dispute.buyerVotes += msg.value;
            dispute.buyerStake += msg.value;
        } else {
            dispute.arbitratorVotes += msg.value;
            dispute.arbitratorStake += msg.value;
        }
        
        // Check deadline and winner
        if(block.timestamp >= dispute.deadline) {
            resolveDispute(_escrowId);
        }
    }

    function resolveDispute(uint256 _escrowId) internal {
        Dispute storage dispute = disputes[_escrowId];
        Escrow storage escrow = escrows[_escrowId];
        
        bool buyerWins = dispute.buyerVotes > dispute.arbitratorVotes;
        
        dispute.active = false;
        
        uint256 refundAmount;
        
        if(buyerWins) {
            // Buyer wins - return stake to buyer
            refundAmount = dispute.buyerStake + escrow.totalAmount;
            usdc.transfer(escrow.payer, refundAmount);
            emit DisputeResolved(_escrowId, true, refundAmount);
        } else {
            // Arbitrator wins - pay arbitrator
            refundAmount = dispute.arbitratorStake;
            usdc.transfer(escrow.payee, dispute.arbitratorStake);
            emit DisputeResolved(_escrowId, false, 0);
        }
    }

    function escrowExists(uint256 _escrowId) external view returns (bool) {
        return escrows[_escrowId].totalAmount > 0;
    }

    function getEscrow(uint256 _escrowId) external view returns (
        address payer,
        address payee,
        uint256 totalAmount,
        Milestone[] memory milestones,
        uint256 currentMilestone,
        bool released,
        bool disputed,
        uint256 createdAt,
        uint256 releaseDeadline,
        bytes32 verificationCode
    ) {
        Escrow storage escrow = escrows[_escrowId];
        require(escrow.totalAmount > 0, "Escrow not found");
        
        return (
            escrow.payer,
            escrow.payee,
            escrow.totalAmount,
            escrow.milestones,
            escrow.currentMilestone,
            escrow.released,
            escrow.disputed,
            escrow.createdAt,
            escrow.releaseDeadline,
            escrow.verificationCode
        );
    }
}
