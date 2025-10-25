# Unread Messages Archaeological Dig

Excavates the 847 messages you swore you'd get back to eventually.

## Overview

The Unread Messages Archaeological Dig system is a decentralized platform built on the Stacks blockchain using Clarity smart contracts. This project addresses the universal challenge of managing overwhelming message backlogs by providing intelligent detection and strategic management capabilities.

## Features

### Too Late To Respond Detector
Identifies messages that have crossed into awkward territory after sitting unread for extended periods (typically 3+ months). This contract helps users prioritize which messages still deserve a response and which have passed the point of no return.

**Key Capabilities:**
- Track message timestamps and response deadlines
- Calculate time elapsed since message receipt
- Flag messages beyond the socially acceptable response window
- Provide analytics on message aging patterns
- Support bulk analysis of message backlogs

### Strategic Seen Receipt Disabler
Prevents evidence of digital avoidance habits by managing read receipts strategically. This contract gives users control over when and how read status is revealed.

**Key Capabilities:**
- Manage read receipt visibility settings
- Implement time-delayed read confirmations
- Configure per-sender read receipt policies
- Maintain privacy while managing communications
- Audit trail of read receipt decisions

## Smart Contracts

### `too-late-to-respond-detector.clar`
Core contract for message aging detection and response window analysis.

### `strategic-seen-receipt-disabler.clar`
Contract for managing read receipt visibility and strategic response timing.

## Technical Stack

- **Blockchain**: Stacks
- **Smart Contract Language**: Clarity
- **Development Framework**: Clarinet
- **Testing**: Vitest + Clarinet

## Installation

### Prerequisites
- [Clarinet](https://docs.hiro.so/clarinet) installed
- Node.js (v16+)
- Git

### Setup

```bash
# Clone the repository
git clone <repository-url>
cd Unread-Messages-Archaeological-Dig

# Install dependencies
npm install

# Run syntax check
clarinet check

# Run tests
npm test
```

## Development

### Creating New Contracts
```bash
clarinet contract new <contract-name>
```

### Testing Contracts
```bash
clarinet test
```

### Console Testing
```bash
clarinet console
```

## Project Structure

```
Unread-Messages-Archaeological-Dig/
├── contracts/
│   ├── too-late-to-respond-detector.clar
│   └── strategic-seen-receipt-disabler.clar
├── tests/
│   ├── too-late-to-respond-detector.test.ts
│   └── strategic-seen-receipt-disabler.test.ts
├── settings/
│   ├── Devnet.toml
│   ├── Testnet.toml
│   └── Mainnet.toml
├── Clarinet.toml
├── package.json
└── README.md
```

## Usage

### Detecting Messages Past Response Window

The too-late-to-respond-detector contract analyzes message timestamps to determine if responding would create more awkwardness than benefit.

### Managing Read Receipts

The strategic-seen-receipt-disabler allows granular control over when messages appear as "read" to senders.

## Configuration

Settings for different networks are available in the `settings/` directory:
- `Devnet.toml` - Local development
- `Testnet.toml` - Stacks testnet deployment
- `Mainnet.toml` - Production deployment

## Contributing

1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Run `clarinet check` to validate
5. Submit a pull request

## License

MIT

## Support

For issues and questions:
- Open an issue on GitHub
- Review the [Clarity documentation](https://docs.stacks.co/clarity)
- Check the [Clarinet guides](https://docs.hiro.so/clarinet)

---

*Because sometimes the best response is knowing when it's too late to respond.*
