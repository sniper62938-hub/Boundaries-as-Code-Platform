## Overview

This PR introduces two core smart contracts for the Boundaries-as-Code-Platform, enabling declarative policy management for time, energy, and favor boundaries on the Stacks blockchain.

## Changes

### Contract Implementations

**policy-linter.clar** (249 lines)
- Validates boundary policies for completeness and clarity
- Enforces minimum requirements for titles, descriptions, time constraints, and exit criteria
- Tracks policy validation statistics and audit trails
- Provides 15 public/read-only functions for policy management
- Flags vague commitments before they become problematic

**consent-webhook.clar** (305 lines)
- Requires explicit acknowledgment for scope changes
- Implements consent request lifecycle (pending → acknowledged/rejected/expired)
- Enforces 144-block expiration window (~24 hours)
- Maintains comprehensive audit trail of all consent requests
- Provides 11 public/read-only functions for consent management

### Key Features

**Policy Linter**
- Minimum title length: 5 characters
- Minimum description length: 20 characters
- Time constraints: 1-8760 hours (1 hour to 1 year)
- Exit criteria validation: minimum 10 characters
- User-specific policy tracking
- Validation statistics dashboard

**Consent Webhook**
- Request-based consent flow
- Target-specific authorization
- Time-based expiration mechanism
- Revocation capability for requesters
- Rejection with reason tracking
- Complete consent history per policy

## Technical Details

Both contracts are written in pure Clarity with:
- No cross-contract calls
- No trait dependencies
- Clean separation of concerns
- Comprehensive error handling (18 unique error codes)
- Extensive data mapping for relationships

### Data Structures

**policy-linter**
- Maps: policies, policy-issues, user-policies
- Counters: policy-counter, total-validated, total-rejected

**consent-webhook**
- Maps: consent-requests, policy-consents, user-consent-requests, user-received-requests
- Counters: consent-counter, total-acknowledged, total-rejected, total-expired

## Testing

✅ Contracts pass `clarinet check` with 3 minor warnings (unchecked data usage)
✅ Syntax validation complete
✅ All functions properly typed

## Use Cases Enabled

1. **Professional Boundaries**
   - Project scope management with clear deliverables
   - Working hours enforcement
   - Resource allocation tracking

2. **Personal Boundaries**
   - Favor tracking with explicit terms
   - Time commitment management
   - Energy budget monitoring

3. **Organizational Policies**
   - Team agreement codification
   - Consent-based decision making
   - Transparent accountability

## Next Steps

- [ ] Add comprehensive test suite
- [ ] Deploy to testnet
- [ ] Create example integrations
- [ ] Build frontend interface

## Contract Addresses

Contracts will be deployed under the `sniper62938-hub` namespace on Stacks blockchain.
