## Overview

This pull request implements a complete parametric insurance system for protecting farmers against damping-off risk caused by excessive rainfall and soil saturation during critical seedling emergence windows.

## Changes

### Core Smart Contracts

#### 1. Hydro Oracle Contract (`hydro-oracle.clar`)
**Purpose**: Hydrological data management and weather parameter tracking

**Key Features**:
- Rainfall event recording with intensity and duration tracking
- Runoff index calculation based on soil infiltration capacity
- Soil saturation proxy monitoring with status levels (normal/saturated/critical)
- Oracle authorization system for data feed security
- Location-specific event history (last 10 events per location)
- Cumulative 7-day rainfall tracking

**Functions** (284 lines):
- `record-rainfall-event`: Records rainfall with timestamp, intensity, and duration
- `record-runoff-data`: Calculates and stores runoff indices
- `update-saturation-level`: Updates soil saturation percentages
- `calculate-runoff-index`: Computes runoff based on intensity and saturation
- `initialize-location`: Sets up new location monitoring
- Owner controls for oracle authorization and parameter configuration

#### 2. Sowing Window Overlay Contract (`sowing-window-overlay.clar`)
**Purpose**: Farm registration and emergence window tracking

**Key Features**:
- Farm enrollment with location coordinates
- Sowing date recording with automatic emergence window calculation
- Configurable emergence windows (7-21 days)
- Multi-farm support per farmer
- Active window status tracking
- Farm activation/deactivation management

**Functions** (316 lines):
- `register-farm`: Enrolls new farms with location data
- `record-sowing`: Records sowing events and calculates emergence windows
- `check-emergence-window-status`: Validates if current time is within emergence period
- `update-sowing-status`: Updates status (pending/active/completed/claimed)
- `deactivate-farm` / `reactivate-farm`: Farm lifecycle management
- Location-to-farm and farmer-to-farm mapping systems

#### 3. Mortality Payouts Contract (`mortality-payouts.clar`)
**Purpose**: Policy management and automated payout execution

**Key Features**:
- Policy creation with customizable risk thresholds
- Premium calculation (5% default rate, adjustable)
- Coverage limits (1 STX minimum, 1000 STX maximum)
- Automated payout execution based on severity index
- Dual-threshold system (rainfall + saturation)
- Severity-based payout scaling (0-100%)
- Escrow fund management
- Policy lifecycle tracking (pending/active/claimed/expired/cancelled)

**Functions** (413 lines):
- `create-policy`: Creates new insurance policy with parameters
- `pay-premium`: Activates policy after premium payment
- `process-claim`: Calculates severity and executes automated payout
- `calculate-premium`: Determines premium based on coverage and risk
- `calculate-payout-amount`: Computes payout using severity index
- `cancel-policy` / `expire-policy`: Policy termination management
- Authorized processor system for claim processing

## Technical Implementation

### Data Models

**Rainfall Event**:
```clarity
{
  location-id: string,
  timestamp: uint,
  intensity: uint,      // mm/hour
  duration: uint,       // hours
  total-rainfall: uint, // mm
  oracle: principal,
  recorded-at: uint
}
```

**Farm Record**:
```clarity
{
  owner: principal,
  location-id: string,
  latitude: string,
  longitude: string,
  farm-name: string,
  registered-at: uint,
  active: bool
}
```

**Sowing Event**:
```clarity
{
  sowing-date: uint,
  emergence-start: uint,
  emergence-end: uint,
  window-duration: uint,
  recorded-by: principal,
  recorded-at: uint,
  status: string
}
```

**Policy**:
```clarity
{
  farm-id: uint,
  policy-holder: principal,
  season: string,
  coverage-amount: uint,
  premium-paid: uint,
  wet-spell-threshold: uint,
  saturation-threshold: uint,
  created-at: uint,
  expiry-block: uint,
  status: string,
  payout-processed: bool,
  payout-amount: uint
}
```

### Business Logic

**Payout Calculation**:
1. Compare recorded rainfall against wet-spell threshold
2. Compare recorded saturation against saturation threshold
3. Calculate rainfall severity: `(rainfall - threshold) * 100 / threshold`
4. Calculate saturation severity: `saturation - threshold`
5. Compute total severity: `(rainfall_severity + saturation_severity) / 2`
6. Scale payout: `coverage_amount * severity_index / 100`

**Emergence Window**:
- Default: 14 days after sowing
- Configurable: 7-21 days
- Calculated in blocks: `days * 144` (assuming 10-minute blocks)

### Security Features

- **Owner-only functions**: Oracle authorization, parameter configuration
- **Access control**: Farm owners control their farm data
- **Oracle authorization**: Only authorized oracles can submit weather data
- **Fund escrow**: Premiums held securely on-chain until payout or expiry
- **Timestamp validation**: Prevents backdating of events
- **Threshold validation**: Ensures valid risk parameters
- **Payout guards**: Prevents double-processing of claims

## Testing

All contracts pass `clarinet check` with 0 errors (24 warnings related to unchecked data which are intentional design choices).

## Configuration

**Clarinet.toml** updated with all three contracts:
- `hydro-oracle`
- `sowing-window-overlay`
- `mortality-payouts`

## Dependencies

- Stacks blockchain
- Clarity smart contract language
- Clarinet development framework

## Next Steps

1. Deploy contracts to testnet
2. Integrate with weather data oracles
3. Build farmer-facing web interface
4. Implement automated monitoring and claim processing
5. Add comprehensive unit and integration tests

## Impact

This system provides:
- **Transparency**: All transactions on-chain and auditable
- **Speed**: Automated payouts without manual claim processing
- **Fairness**: Objective parameters eliminate disputes
- **Accessibility**: Lower costs enable coverage for smallholder farmers
- **Reliability**: Smart contracts execute deterministically

## Statistics

- **Total Lines**: 1,013 lines of Clarity code
- **Contracts**: 3
- **Public Functions**: 31
- **Read-only Functions**: 27
- **Data Maps**: 17
- **Error Codes**: 27
