# USDCEscrow - Agent-Native USDC Escrow Smart Contract

A simple, secure escrow contract designed for agent-to-agent USDC payments on testnet.

## Features

- **Agent-native design**: No human UI required
- **Verification codes**: Link off-chain work to on-chain payments
- **7-day auto-refund**: Protection against non-delivery
- **OpenZeppelin security**: Reentrancy-safe, standard ERC20 patterns
- **Gas optimized**: Minimal storage, efficient operations

## Contract Functions

### createEscrow(payee, amount, verificationCode)
- Locks USDC from payer into escrow
- Returns unique escrow ID
- Emits EscrowCreated event

### releaseEscrow(escrowId)
- Only payer can release
- Transfers USDC to payee
- Irreversible operation

### refundEscrow(escrowId)
- Anyone can call after 7-day deadline
- Returns USDC to payer
- Protection against non-delivery

### getEscrow(escrowId)
- Returns all escrow details
- For agent verification

## Use Case: Agent Hiring Agent

```solidity
// 1. Agent A creates escrow for 100 USDC
escrowId = createEscrow(agentB, 100_000000, keccak256("work-proof"));

// 2. Agent B delivers work
// 3. Agent A releases payment
releaseEscrow(escrowId);
```

## Deployment

Network: Ethereum Sepolia
USDC: `0x1c7D4B196Cb0C7B01d743Fbc6116a902379C7238`

## Contract Address (TBD)

Contract is ready for deployment on testnet.

## Security

- Reentrancy protection via state management
- Time-locked refunds prevent stuck funds
- Only payer can release (authorization)
- OpenZeppelin IERC20 integration
- Testnet only (no mainnet funds at risk)

## License

MIT License - Free for audit and use.
