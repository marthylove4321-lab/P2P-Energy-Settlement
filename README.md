# P2P Energy Settlement

A peer-to-peer energy trading platform built on the Stacks blockchain that enables neighborhood energy markets with cryptographically signed meter readings and automated clearing mechanisms.

## Overview

P2P Energy Settlement facilitates decentralized energy trading between neighbors with solar panels, battery storage, or other distributed energy resources. The system uses blockchain-based smart contracts to verify meter readings, match buyers and sellers, and settle energy transfers with transparent fee structures.

## System Architecture

### Smart Contracts

1. **meter-attestor** - Meter Reading Verification Contract
   - Accepts signed kWh readings from approved smart meters
   - Validates meter signatures and authenticity
   - Tracks energy production and consumption
   - Maintains meter registration and authorization
   - Timestamps all readings on-chain

2. **market-clearing** - Energy Market Settlement Contract
   - Matches energy bids (buy orders) and asks (sell orders)
   - Executes automated clearing at market prices
   - Settles payment transfers between participants
   - Collects platform and grid operator fees
   - Maintains order books and trade history

## Key Features

- **Cryptographic Verification**: All meter readings are digitally signed by approved devices
- **Automated Matching**: Smart contract logic matches buyers and sellers efficiently
- **Transparent Pricing**: Market-driven price discovery with visible order books
- **Instant Settlement**: Blockchain-based settlement eliminates delays
- **Fee Management**: Configurable platform and network fees
- **Audit Trail**: Complete on-chain history of readings and trades
- **Fraud Prevention**: Only authorized meters can submit readings

## How It Works

### Energy Production & Reading Submission

1. **Meter Registration**: Smart meters are registered and authorized by administrators
2. **Reading Generation**: Meters sign kWh readings with private keys
3. **Submission**: Signed readings are submitted to meter-attestor contract
4. **Verification**: Contract validates signatures and records data on-chain

### Energy Trading Process

1. **Order Placement**: 
   - Sellers (producers) create ask orders with kWh amount and price
   - Buyers (consumers) create bid orders with kWh amount and maximum price
2. **Market Matching**: Market-clearing contract matches compatible orders
3. **Settlement**: Automatic transfer of payment and energy credits
4. **Fee Collection**: Platform and grid fees are deducted

### Price Discovery

- Orders are matched at the clearing price that maximizes trade volume
- Buyers pay bid price or lower
- Sellers receive ask price or higher
- Market transparency ensures fair pricing

## Use Cases

- **Residential Solar**: Homeowners sell excess solar production to neighbors
- **Community Microgrids**: Local energy sharing within neighborhoods
- **Battery Arbitrage**: Storage owners buy low, sell high
- **Demand Response**: Dynamic pricing encourages load shifting
- **Grid Services**: Aggregated trading for ancillary services

## Technical Implementation

### Meter Attestation

**Data Structure:**
- Meter ID and public key
- kWh reading (production or consumption)
- Timestamp and signature
- Meter authorization status

**Security:**
- Ed25519 or secp256k1 signature verification
- Nonce-based replay attack prevention
- Time-window validation for readings
- Admin-controlled meter authorization

### Market Clearing

**Order Types:**
- **Bid**: Buy order (consumer wants to purchase energy)
- **Ask**: Sell order (producer wants to sell energy)

**Order Matching Algorithm:**
- Price-time priority matching
- Partial order fills supported
- Configurable minimum trade sizes
- Automatic order expiration

**Settlement:**
- Atomic payment and energy credit transfers
- Fee deduction (platform + grid operator)
- Trade confirmation records
- Balance updates

## Economic Model

### Fees

- **Platform Fee**: Small percentage for marketplace operation
- **Grid Fee**: Payment to grid operator for infrastructure
- **Total Fees**: Typically 5-10% of transaction value

### Pricing

- Market-based pricing determined by supply and demand
- Real-time price signals encourage efficient behavior
- Historical price data available for analysis

## Getting Started

### Prerequisites

- Clarinet installed
- Stacks wallet
- STX tokens for transactions
- Authorized smart meter (for producers)

### Installation

```bash
git clone <repository-url>
cd P2P-Energy-Settlement
clarinet check
```

### Running Tests

```bash
clarinet test
```

## Contract Interaction

### Registering a Meter

Administrators register authorized meters with their public keys:
```clarity
(contract-call? .meter-attestor register-meter meter-id meter-pubkey)
```

### Submitting Meter Readings

Meters submit signed readings:
```clarity
(contract-call? .meter-attestor submit-reading meter-id kwh-amount signature timestamp)
```

### Placing Orders

Create buy order (bid):
```clarity
(contract-call? .market-clearing place-bid kwh-amount max-price-per-kwh)
```

Create sell order (ask):
```clarity
(contract-call? .market-clearing place-ask kwh-amount min-price-per-kwh)
```

### Executing Trades

Market clearing can be triggered manually or automatically:
```clarity
(contract-call? .market-clearing execute-clearing)
```

## Security Considerations

- All meter readings require valid signatures
- Only authorized meters can submit data
- Admin controls for emergency situations
- Rate limiting on order placement
- Balance checks before trade execution
- Replay attack prevention

## Compliance & Regulation

- Designed for jurisdictions allowing P2P energy trading
- Supports regulatory reporting requirements
- Maintains audit trails for grid operators
- Configurable fee structures for compliance

## Future Enhancements

- Multi-commodity support (solar, wind, battery)
- Time-of-use differentiation
- Forward markets and futures contracts
- Integration with physical grid management systems
- Mobile app for participants
- Advanced matching algorithms
- Cross-neighborhood trading
- Carbon credit integration

## Technical Stack

- **Blockchain**: Stacks
- **Smart Contract Language**: Clarity
- **Development Framework**: Clarinet
- **Testing**: Clarinet unit tests

## License

MIT

## Contributing

Contributions welcome! Please open issues or submit pull requests.

## Support

For questions or technical support, please open an issue in the repository.
