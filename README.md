# Creator-Revshare-Engine

A decentralized revenue sharing and attribution system for user-generated content (UGC) platforms, built on the Stacks blockchain using Clarity smart contracts.

## Overview

Creator-Revshare-Engine provides transparent, automated revenue distribution for content creators on UGC platforms. The system tracks content lineage, detects remixes and derivatives, calculates attribution weights, and executes multi-currency payouts with built-in fraud detection.

## Key Features

### Attribution & Lineage Tracking
- **Content Graph**: Maintains a directed acyclic graph (DAG) of content relationships
- **Remix Detection**: Automatically identifies derivative works and remix chains
- **Weight Calculation**: Computes fair attribution weights based on contribution depth and impact
- **Version History**: Tracks content evolution and transformation over time

### Revenue Distribution
- **Automated Splits**: Calculates and distributes revenue shares based on attribution weights
- **Multi-Currency Support**: Handles payouts in multiple cryptocurrencies and tokens
- **Fraud Prevention**: Built-in checks to prevent manipulation and double-claiming
- **Batch Processing**: Efficient settlement of multiple payouts in single transactions

## Architecture

The system consists of two primary smart contracts:

### 1. Attribution Graph Contract (`attribution-graph.clar`)
Manages the content relationship graph and attribution logic:
- Content registration and metadata storage
- Parent-child relationship tracking
- Remix chain analysis
- Attribution weight computation
- Content versioning and updates

### 2. Settlements Contract (`settlements.clar`)
Handles revenue distribution and payout execution:
- Revenue split calculation
- Fraud detection and validation
- Multi-currency payout processing
- Settlement history and auditing
- Dispute resolution support

## Use Cases

### Content Platforms
- Video sharing platforms with remix culture
- Music streaming services with sampling/covers
- Art marketplaces with derivative works
- Writing platforms with collaborative content

### Creator Scenarios
- **Original Creator**: Earns revenue from original content and all derivatives
- **Remix Artist**: Shares revenue with original creators based on contribution
- **Collaborative Work**: Multiple creators receive proportional shares
- **Content Evolution**: Revenue follows content through transformation chains

## Technical Details

### Content Registration
```clarity
;; Register new content
(register-content content-id creator-principal metadata-uri parent-id)

;; Returns: Content record with attribution weights
```

### Revenue Distribution
```clarity
;; Process revenue share
(distribute-revenue content-id total-amount currency-type)

;; Automatically splits and distributes to all contributors
```

### Attribution Calculation
The system uses a weighted algorithm that considers:
- **Direct Contribution**: Original creation vs. derivative work
- **Chain Depth**: Position in the remix/derivative chain
- **Content Similarity**: Percentage of original content retained
- **Time Decay**: Adjustments for historical content

### Fraud Prevention
Built-in safeguards include:
- Double-claim detection
- Circular dependency prevention
- Invalid parent verification
- Payout threshold validation
- Rate limiting on distributions

## Smart Contract Interactions

### For Platform Operators
1. Initialize contracts with platform parameters
2. Set minimum payout thresholds
3. Configure supported currencies
4. Manage dispute resolution

### For Content Creators
1. Register content with metadata
2. Specify parent content (for remixes)
3. Claim revenue distributions
4. View attribution history

### For Viewers/Consumers
1. Query content lineage
2. View revenue distribution
3. Verify attribution weights
4. Track settlement history

## Security Features

- **Access Control**: Role-based permissions for platform operators and creators
- **Immutable Records**: Content relationships permanently recorded on-chain
- **Transparent Calculations**: All attribution weights publicly verifiable
- **Tamper-Proof**: Revenue distributions cannot be altered after execution

## Revenue Flow

```
Original Content (100% weight)
    ↓
Remix 1 (70% weight to original, 30% to remixer)
    ↓
Remix 2 (40% original, 40% remix1, 20% remix2)
    ↓
Revenue flows up the chain proportionally
```

## Getting Started

### Prerequisites
- Clarinet installed ([Installation Guide](https://docs.hiro.so/clarinet))
- Stacks wallet for testing
- Node.js and npm for testing framework

### Installation
```bash
# Clone the repository
git clone https://github.com/giftdharmann-dot/Creator-Revshare-Engine.git

# Navigate to project directory
cd Creator-Revshare-Engine

# Install dependencies
npm install

# Run contract checks
clarinet check

# Run tests
npm test
```

### Testing
```bash
# Check contract syntax
clarinet check

# Run all tests
clarinet test

# Run specific test file
npm test attribution-graph.test.ts
```

## Configuration

### Clarinet.toml
Project configuration and contract definitions are managed in `Clarinet.toml`. Default settings include:
- Network configurations (devnet, testnet, mainnet)
- Contract deployment parameters
- Testing environment setup

### Platform Parameters
Customize these values in the contracts:
- Minimum payout threshold
- Maximum attribution depth
- Fraud detection sensitivity
- Currency support list

## Development

### Project Structure
```
Creator-Revshare-Engine/
├── contracts/
│   ├── attribution-graph.clar    # Content lineage and attribution
│   └── settlements.clar           # Revenue splits and payouts
├── tests/
│   ├── attribution-graph.test.ts
│   └── settlements.test.ts
├── settings/
│   ├── Devnet.toml
│   ├── Testnet.toml
│   └── Mainnet.toml
├── Clarinet.toml
├── package.json
└── README.md
```

### Adding New Features
1. Define feature requirements
2. Update contract logic
3. Add corresponding tests
4. Run `clarinet check` to validate
5. Test on devnet before deployment

## Deployment

### Testnet Deployment
```bash
# Deploy to testnet
clarinet deploy --testnet

# Verify deployment
clarinet console --testnet
```

### Mainnet Deployment
```bash
# Final checks
clarinet check
clarinet test

# Deploy to mainnet
clarinet deploy --mainnet
```

## Governance & Upgrades

The system supports:
- **Parameter Updates**: Adjustable thresholds and weights
- **Emergency Pause**: Platform operator can pause distributions
- **Dispute Resolution**: Manual override for contested attributions
- **Upgrade Path**: Contract migration strategy for major updates

## Limitations & Considerations

- **Gas Costs**: Complex attribution chains may require higher transaction fees
- **Finality**: Revenue distributions are irreversible once executed
- **Scalability**: Very deep remix chains may hit computational limits
- **Subjectivity**: Attribution weights are algorithmic, may not capture nuanced contributions

## Future Enhancements

- Machine learning-based attribution scoring
- Cross-chain revenue distribution
- NFT integration for content ownership
- Real-time streaming revenue splits
- DAO governance for platform parameters

## Contributing

Contributions are welcome! Please follow these guidelines:
1. Fork the repository
2. Create a feature branch
3. Add tests for new functionality
4. Ensure all tests pass
5. Submit a pull request with detailed description

## License

This project is open source and available under the MIT License.

## Support

For issues, questions, or contributions:
- GitHub Issues: [Report a bug](https://github.com/giftdharmann-dot/Creator-Revshare-Engine/issues)
- Discussions: [Join the conversation](https://github.com/giftdharmann-dot/Creator-Revshare-Engine/discussions)

## Acknowledgments

Built with:
- [Clarity](https://clarity-lang.org/) - Smart contract language
- [Stacks Blockchain](https://www.stacks.co/) - Bitcoin-secured blockchain
- [Clarinet](https://github.com/hirosystems/clarinet) - Development and testing framework

---

**Note**: This system is designed for transparent, automated revenue sharing on UGC platforms. Always test thoroughly on testnet before mainnet deployment.
