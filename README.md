# Excess Rain Seedling Damping-Off Index

## Overview

The Excess Rain Seedling Damping-Off Index is a parametric insurance system built on the Stacks blockchain using Clarity smart contracts. This system provides automated cover for damping-off risk due to saturated soils and prolonged wet spells post-sowing, protecting farmers from seedling mortality caused by excessive rainfall.

## Problem Statement

Damping-off is a devastating seedling disease that occurs when soils remain saturated after sowing, creating conditions favorable for fungal pathogens. This leads to:
- Seedling mortality during critical emergence windows
- Complete crop failure in severe cases
- Significant financial losses for farmers
- Difficulty in obtaining traditional insurance coverage

## Solution

This parametric insurance platform uses on-chain smart contracts to automatically trigger payouts based on predefined weather parameters, eliminating the need for manual claim assessments. The system monitors rainfall bursts, runoff indices, and soil saturation proxies to determine when conditions exceed calibrated risk thresholds.

## Architecture

The system consists of three interconnected smart contracts:

### 1. Hydro Oracle Contract
**Purpose**: Data ingestion and hydrological parameter tracking

**Key Features**:
- Records rainfall burst events with intensity and duration
- Calculates runoff index based on soil infiltration capacity
- Maintains soil saturation proxy values
- Provides data validation and timestamp verification
- Oracle authorization and data feed management

**Core Functions**:
- Rainfall event recording
- Runoff calculation
- Saturation level updates
- Historical data queries

### 2. Sowing Window Overlay Contract
**Purpose**: Farm registration and critical timing management

**Key Features**:
- Farm enrollment with location data
- Sowing date registration
- Emergence window calculation (typically 7-21 days post-sowing)
- Window status tracking
- Multi-farm support per farmer

**Core Functions**:
- Farm registration
- Sowing event recording
- Window period management
- Farm data retrieval

### 3. Mortality Payouts Contract
**Purpose**: Policy management and automated payout execution

**Key Features**:
- Policy creation with customizable parameters
- Premium collection and escrow management
- Automated payout triggers based on wet-spell severity
- Calibrated threshold system
- Claim processing and fund distribution
- Policy lifecycle management

**Core Functions**:
- Policy underwriting
- Premium payment processing
- Risk assessment
- Payout calculation and execution
- Policy status tracking

## How It Works

1. **Enrollment**: Farmers register their farms and provide sowing dates
2. **Policy Creation**: Farmers purchase coverage by paying premiums
3. **Monitoring**: The system continuously monitors rainfall and soil conditions via oracle data
4. **Risk Assessment**: When wet-spell severity exceeds calibrated limits during emergence windows, the system flags the event
5. **Automated Payout**: Smart contracts automatically execute payouts to affected farmers without requiring manual claims

## Technical Stack

- **Blockchain**: Stacks
- **Smart Contract Language**: Clarity
- **Development Framework**: Clarinet
- **Testing**: Vitest + Clarity testing suite

## Contract Specifications

### Data Models

**Rainfall Event**:
- Timestamp
- Intensity (mm/hour)
- Duration (hours)
- Location identifier

**Farm Record**:
- Farm ID
- Owner address
- Location coordinates
- Sowing date
- Emergence window (start/end)

**Policy**:
- Policy ID
- Farm reference
- Coverage amount
- Premium paid
- Risk thresholds
- Active status
- Payout status

## Benefits

### For Farmers
- **Fast Payouts**: Automated execution eliminates lengthy claim processes
- **Transparency**: On-chain records provide complete audit trail
- **Affordability**: Parametric model reduces administrative overhead
- **Reliability**: Smart contracts ensure objective, tamper-proof execution

### For Insurers
- **Reduced Costs**: Automated claims processing
- **Lower Fraud Risk**: Objective parameters eliminate subjective assessments
- **Scalability**: Smart contracts handle thousands of policies efficiently
- **Risk Management**: Data-driven approach enables better pricing

## Development Setup

### Prerequisites
```bash
# Install Clarinet
# Visit: https://github.com/hirosystems/clarinet

# Verify installation
clarinet --version
```

### Project Setup
```bash
# Clone repository
git clone <repository-url>
cd Excess-Rain-Seedling-Damping-Off-Index

# Install dependencies
npm install

# Run tests
npm test

# Check contract syntax
clarinet check
```

### Testing
```bash
# Run all tests
clarinet test

# Run specific test file
clarinet test tests/hydro-oracle_test.ts
```

## Configuration

The system uses configurable parameters in `Clarinet.toml`:

- Network settings (Mainnet, Testnet, Devnet)
- Contract deployment order
- Account configurations

## Security Considerations

- **Oracle Authorization**: Only authorized oracles can submit weather data
- **Fund Escrow**: Premium funds are securely escrowed on-chain
- **Access Control**: Policy management restricted to authorized parties
- **Immutable Records**: All transactions recorded permanently on blockchain
- **Time Validation**: Timestamp verification prevents backdating

## Roadmap

- [ ] Phase 1: Core contract deployment (hydro-oracle, sowing-window-overlay, mortality-payouts)
- [ ] Phase 2: Oracle integration with weather data providers
- [ ] Phase 3: Web interface for farmer enrollment
- [ ] Phase 4: Mobile app development
- [ ] Phase 5: Multi-region expansion
- [ ] Phase 6: Integration with IoT soil sensors

## Contributing

Contributions are welcome! Please follow these guidelines:

1. Fork the repository
2. Create a feature branch
3. Write tests for new functionality
4. Ensure all tests pass with `clarinet test`
5. Submit a pull request with detailed description

## License

MIT License - See LICENSE file for details

## Support

For questions or support:
- Open an issue in the GitHub repository
- Contact: [Your contact information]

## Acknowledgments

This project addresses a critical need in agricultural risk management, providing farmers with accessible, transparent, and efficient insurance coverage against weather-related seedling losses.

---

**Disclaimer**: This system is designed for parametric insurance purposes. Payouts are based solely on predefined parameters and do not constitute traditional insurance coverage. Users should understand the risks and limitations of parametric insurance products.
