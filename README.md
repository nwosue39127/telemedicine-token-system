
## Overview

The Telemedicine Access Token System creates a decentralized marketplace where healthcare providers can offer virtual consultation services through blockchain-verified access tokens. Patients purchase these tokens to schedule and access medical consultations, ensuring transparent pricing and verifiable service delivery.

## Core Features

### For Healthcare Providers
- Register as verified medical practitioners on the blockchain
- Configure consultation pricing and availability slots
- Issue tokenized access passes for scheduled consultations
- Track consultation history and patient interactions
- Manage earnings and withdrawal of consultation fees
- Update practice status and availability

### For Patients
- Purchase consultation access tokens from registered providers
- Schedule consultations based on token availability
- Transfer unused tokens to other patients
- View consultation history and provider ratings
- Request refunds for unused tokens within policy windows
- Access lifetime medical consultation records

### Platform Administration
- Verify and approve healthcare provider registrations
- Monitor platform-wide consultation metrics
- Collect platform fees from transactions
- Manage dispute resolution between parties
- Update system parameters and fee structures

## Technical Architecture

### Token Management
Each consultation access token represents a single consultation session with a specific healthcare provider. Tokens are non-fungible in nature, tied to individual consultation slots with embedded metadata including provider identity, consultation type, scheduled time, and token expiration.

### Security Model
- Multi-signature verification for provider registration
- Time-locked token redemption to prevent fraud
- Escrow mechanism for payment protection
- Immutable consultation records on-chain
- Role-based access controls

## Smart Contract Functions

### Provider Operations
- `register-provider`: Submit application to become verified healthcare provider
- `update-consultation-rate`: Modify pricing for consultation services
- `issue-access-token`: Create consultation token for patient
- `complete-consultation`: Mark session as completed and release payment
- `withdraw-earnings`: Transfer accumulated fees to provider wallet

### Patient Operations
- `purchase-token`: Buy consultation access token from provider
- `schedule-consultation`: Book specific time slot using token
- `transfer-token`: Send unused token to another patient
- `request-refund`: Initiate refund process for unused token
- `rate-provider`: Submit feedback after consultation completion

### Read-Only Functions
- `get-provider-info`: Retrieve provider profile and availability
- `get-token-details`: Fetch metadata for specific access token
- `get-consultation-history`: View past consultations for patient or provider
- `calculate-platform-fee`: Compute fee for given transaction amount

## Installation & Setup

### Prerequisites
- Clarinet CLI installed
- Stacks blockchain wallet
- Node.js and npm

### Project Setup
```bash
clarinet new telemedicine-token-system
cd telemedicine-token-system
clarinet contract new telemedicine-access-token
clarinet check
npm install
```

### Running Tests
```bash
clarinet test
npm test
```

## Usage Example

### Provider Registration
Providers submit registration with credentials and specialty information, awaiting platform approval before accepting consultations.

### Token Purchase Flow
1. Patient browses available providers and consultation rates
2. Patient purchases access token by transferring payment
3. Token is minted and assigned to patient wallet
4. Patient schedules consultation within token validity period
5. Provider conducts consultation and marks as complete
6. Payment is released from escrow to provider

### Refund Process
Patients can request refunds for unused tokens within 24 hours of purchase, subject to provider cancellation policies.

## Configuration

Platform parameters are defined in `Clarinet.toml` including:
- Minimum consultation pricing
- Platform fee percentages
- Token expiration periods
- Refund policy windows

## Security Considerations

- All provider credentials verified off-chain before blockchain registration approval
- Patient payment held in escrow until consultation completion
- Time-locked redemption prevents token manipulation
- Provider reputation system discourages fraudulent behavior
- Emergency pause mechanism for platform administrators

## License

MIT License

## Support

For technical support or provider verification inquiries, contact the platform administrators through designated channels.
