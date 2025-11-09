# Decentralized Rental Housing Platform

A peer-to-peer rental marketplace connecting tenants and landlords without property management fees. Smart contracts automate lease agreements, deposits, and rent payments while reducing housing costs by 15%, protecting tenant deposits, and resolving disputes efficiently.

## Overview

This platform leverages blockchain technology to eliminate intermediaries in the rental housing market, providing:

- **Cost Reduction**: Reduces housing costs by 15% by removing property management fees
- **Deposit Protection**: Security deposits held in smart contract escrow with transparent release conditions
- **Fast Dispute Resolution**: Resolves disputes in 72 hours vs traditional 6 months
- **Automated Payments**: Rent payments processed automatically with built-in late fee enforcement
- **Reputation System**: Privacy-preserving tenant and landlord reputation tracking

## Smart Contracts

### 1. Lease Management and Payments

Creates digital lease agreements with terms encoded in smart contracts:

- **Lease Creation**: Rent amount, due dates, and terms stored on-chain
- **Escrow System**: Security deposits held in escrow released based on move-out inspections
- **Automated Rent**: Scheduled rent payments with late fee enforcement and grace periods
- **Maintenance Tracking**: Request tracking with response time accountability
- **Subletting**: Landlord-approved subletting mechanisms through smart contract conditions

### 2. Tenant Screening and Reputation

Builds trust through decentralized reputation:

- **Tenant Reputation**: Scores based on rental history, on-time payments, and property care
- **Privacy-Preserving Verification**: Credit checks and income verification without exposing full financial details
- **Landlord Reputation**: Tracks responsiveness, property condition, and fair treatment
- **Dispute Resolution**: Photo evidence submission with neutral arbitrator resolution
- **Incentive System**: Rewards good tenants with lower deposits and renewal incentives

## Technology Stack

- **Blockchain**: Stacks (Bitcoin L2)
- **Smart Contract Language**: Clarity
- **Development Framework**: Clarinet
- **Testing**: Vitest

## Getting Started

### Prerequisites

- [Clarinet](https://docs.hiro.so/clarinet/installation) installed
- Node.js and npm

### Installation

```bash
npm install
```

### Running Tests

```bash
npm test
```

### Contract Verification

```bash
clarinet check
```

## Project Structure

```
decentralized-rental-housing-platform/
├── contracts/
│   ├── lease-management-and-payments.clar
│   └── tenant-screening-and-reputation.clar
├── tests/
├── settings/
├── Clarinet.toml
└── package.json
```

## Benefits

### For Tenants

- Lower total rental costs
- Protected security deposits
- Transparent lease terms
- Build portable reputation
- Fast dispute resolution

### For Landlords

- Reduced vacancy costs
- Automated rent collection
- Verified tenant screening
- Lower management overhead
- Protected property rights

## License

MIT

## Contributing

Contributions welcome! Please open an issue or submit a pull request.
