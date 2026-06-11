# Agent Credit Score

> **The standard for grading AI agent payment behavior**

An open-source Solidity smart contract system that scores AI agent payment behavior on a 0-850 scale — the same range used for human credit scores. Built for the emerging AI agent economy where Mastercard, Visa, and Circle are racing to enable autonomous agent payments but nobody has built the scoring layer yet.

---

## Why This Exists

The AI agent economy is about to explode:

- **Mastercard** is building infrastructure for AI agents to make purchases autonomously
- **Visa** launched its Agent Commerce Protocol for AI-to-AI transactions
- **Circle** (USDC) wants to be the settlement layer for agent payments
- **Anthropic**, **OpenAI**, and **Google** are giving agents wallets and spending power

But there's a critical gap: **no standardized way to evaluate whether an AI agent is a reliable payer.**

When an AI agent buys cloud compute, books a flight, or settles an invoice with another agent, how do you know if it will actually pay? You need a credit score — but for agents.

Agent Credit Score fills that gap. It's an on-chain scoring system that tracks payment behavior, penalizes delinquency, rewards recovery, and gives every AI agent a portable, verifiable credit profile.

---

## Architecture

```
┌─────────────────────────────────────────────────────┐
│                  Payment Platforms                    │
│         (Mastercard / Visa / Circle / Stripe)        │
└──────────────────────┬──────────────────────────────┘
                       │ reportPayment() / reportDelinquency()
                       ▼
┌─────────────────────────────────────────────────────┐
│              AgentCreditScore.sol                     │
│                                                      │
│  ┌──────────────────────────────────────────────┐   │
│  │         ScoreCalculator Library               │   │
│  │                                               │   │
│  │  ┌─────────────┐  ┌──────────────────┐      │   │
│  │  │  Timeliness  │  │  Utilization     │      │   │
│  │  │   (30%)      │  │   (25%)          │      │   │
│  │  └─────────────┘  └──────────────────┘      │   │
│  │  ┌─────────────┐  ┌──────────────────┐      │   │
│  │  │ Consistency  │  │  Diversity       │      │   │
│  │  │   (20%)      │  │   (15%)          │      │   │
│  │  └─────────────┘  └──────────────────┘      │   │
│  │  ┌─────────────────────────────────────┐    │   │
│  │  │         Recovery (10%)               │    │   │
│  │  └─────────────────────────────────────┘    │   │
│  └──────────────────────────────────────────────┘   │
│                                                      │
│  Events: ScoreUpdated, PaymentReported,              │
│          DelinquencyReported, RecoveryEvent           │
└──────────────────────┬──────────────────────────────┘
                       │ getScore()
                       ▼
┌─────────────────────────────────────────────────────┐
│                 DApps & Consumers                     │
│      (Lending protocols, merchant trust, agents)     │
└─────────────────────────────────────────────────────┘
```

---

## Score Dimensions

The Agent Credit Score is calculated from 5 weighted dimensions:

| Dimension           | Weight | Description                                        |
| ------------------- | ------ | -------------------------------------------------- |
| Payment Timeliness  | 30%    | On-time vs late vs missed payments                 |
| Utilization Ratio   | 25%    | How much of available credit the agent uses        |
| Payment Consistency | 20%    | Regularity and predictability of payment behavior   |
| Portfolio Diversity | 15%    | Range of different payment types processed          |
| Recovery Behavior   | 10%    | How the agent handles and recovers from mistakes    |

### Score Ranges

| Range   | Rating     | Description                                      |
| ------- | ---------- | ------------------------------------------------ |
| 800-850 | Excellent  | Agent always pays on time, diverse, consistent   |
| 740-799 | Very Good  | Rarely misses payments, strong history           |
| 670-739 | Good       | Generally reliable with minor issues             |
| 580-669 | Fair       | Some delinquency, recovering behavior            |
| 300-579 | Poor       | Significant payment issues                       |
| 0-299   | Very Poor  | Severe delinquency, no payment history           |

---

## Installation

### Prerequisites

- [Foundry](https://book.getfoundry.sh/getting-started/installation)
- Solidity 0.8.20+

### Setup

```bash
# Clone the repository
git clone https://github.com/gentech-labs/agent-credit-score.git
cd agent-credit-score

# Install dependencies
forge install

# Build
forge build

# Run tests
forge test
```

---

## Usage

### Deploy

```solidity
import {AgentCreditScore} from "src/AgentCreditScore.sol";

AgentCreditScore scorer = new AgentCreditScore();
```

### Report a Payment

```solidity
scorer.reportPayment(
    agentAddress,
    1000,            // amount in USDC
    paymentTypeHash, // e.g., keccak256("cloud_compute")
    true             // on-time
);
```

### Report Delinquency

```solidity
scorer.reportDelinquency(
    agentAddress,
    500,   // missed amount
    reason // keccak256("insufficient_funds")
);
```

### Get Score

```solidity
uint256 score = scorer.getScore(agentAddress);
// Returns 0-850
```

### Get Full Credit Profile

```solidity
IAgentCreditScore.CreditScore memory profile = scorer.getCreditProfile(agentAddress);
```

---

## Project Structure

```
agent-credit-score/
├── src/
│   ├── AgentCreditScore.sol          # Main scoring contract
│   ├── interfaces/
│   │   └── IAgentCreditScore.sol     # Interface & structs
│   └── libraries/
│       └── ScoreCalculator.sol       # Pure scoring functions
├── test/
│   └── AgentCreditScore.t.sol        # Foundry tests
├── docs/
│   ├── FRAMEWORK.md                   # Framework documentation
│   └── INTEGRATION.md                 # Integration guide
├── foundry.toml
├── LICENSE
└── README.md
```

---

## Contributing

Contributions are welcome! Here's how to get started:

1. **Fork** the repository
2. **Create** a feature branch (`git checkout -b feature/amazing-feature`)
3. **Commit** your changes (`git commit -m 'Add amazing feature'`)
4. **Push** to the branch (`git push origin feature/amazing-feature`)
5. **Open** a Pull Request

### Development Guidelines

- All code must pass `forge test`
- New scoring dimensions must include weight allocation rationale
- Documentation updates required for any API changes
- Follow NatSpec documentation standards
- Keep the score formula transparent and auditable

### Issues

Found a bug or have a feature request? Open an issue on GitHub.

---

## Roadmap

- [ ] Oracle integration for off-chain payment data
- [ ] Multi-chain deployment (Ethereum, Base, Arbitrum)
- [ ] Time-decay weighting for historical payments
- [ ] Agent reputation NFTs
- [ ] Integration with Mastercard/Visa agent protocols
- [ ] Cross-chain score aggregation
- [ ] Governance token for parameter updates

---

## License

MIT License — see [LICENSE](LICENSE) for details.

---

## Acknowledgments

Built by **GenTech Labs** for the AI agent economy. Designed to be the credit scoring standard that Mastercard, Visa, and Circle never built themselves.
