# International Trade Bond Escrow Contract

## Overview

This smart contract provides an automated escrow system for customs bonds in cross-border trade operations. It manages bond deposits from importers with compliance-driven release or forfeiture logic, enabling transparent and trustless handling of customs guarantees.

## Contract Purpose

The contract serves as an intermediary that holds bond deposits from importers engaged in international trade. Authorized customs officials verify compliance with trade regulations, and based on their verification, bonds are either released back to importers or forfeited to the contract administrator.

## Key Features

- **Automated Bond Management**: Creates and tracks customs bonds throughout their lifecycle
- **Role-Based Access Control**: Distinguishes between contract administrator, authorized customs officials, and importers
- **Compliance Verification**: Records official verification decisions with audit trails
- **Time-Bound Enforcement**: Automatically handles expired bonds that miss compliance deadlines
- **Transparent Processing**: All bond states and verifications are recorded on-chain

## Core Concepts

### Bond Lifecycle

Bonds progress through three primary states:

1. **Active**: Bond is created and awaiting compliance verification
2. **Released**: Verification passed, funds returned to importer
3. **Forfeited**: Verification failed or expired, funds retained by contract

### Verification Status

Each bond maintains a separate verification status:

- **Pending**: Awaiting official review
- **Passed**: Compliant with trade regulations
- **Failed**: Non-compliant or expired

### Roles

- **Contract Administrator**: Deploys contract, authorizes officials, withdraws forfeited funds
- **Authorized Officials**: Customs officials who verify compliance and trigger bond outcomes
- **Importers**: Create bonds by depositing funds and receive releases upon compliance

## Constants and Constraints

### Bond Amount Limits

- Minimum bond: 1,000,000 microSTX (1 STX)
- Maximum bond: 1,000,000,000,000 microSTX (1,000,000 STX)

### Time Constraints

- Maximum compliance period: 52,560 blocks (approximately 1 year)
- Expiration must be in the future when creating a bond

### Status Codes

- Active: 1
- Released: 2
- Forfeited: 3

- Verification Pending: 0
- Verification Passed: 1
- Verification Failed: 2

## Public Functions

### Administrative Functions

#### authorize-official

Grants customs official status to a principal address.

**Parameters:**
- `official`: Principal address to authorize

**Authorization:** Contract administrator only

**Returns:** `(ok true)` on success

#### deauthorize-official

Revokes customs official authorization.

**Parameters:**
- `official`: Principal address to deauthorize

**Authorization:** Contract administrator only

**Returns:** `(ok true)` on success

#### withdraw-forfeited-funds

Withdraws forfeited bond funds from the contract.

**Parameters:**
- `amount`: Amount in microSTX to withdraw

**Authorization:** Contract administrator only

**Returns:** `(ok true)` on success

### Importer Functions

#### create-bond

Creates a new customs bond by depositing STX into escrow.

**Parameters:**
- `amount`: Bond amount in microSTX
- `expiration-block`: Block height when bond expires
- `declaration-hash`: Hash of customs declaration (32 bytes)
- `conditions`: Release conditions description (max 500 characters)

**Authorization:** Any valid principal

**Returns:** `(ok bond-id)` containing the new bond identifier

**Validations:**
- Amount must be within min/max limits
- Expiration must be future and within max period
- Declaration hash must be non-zero
- Conditions string must not be empty
- Transfers specified STX amount to contract

### Official Functions

#### verify-compliance

Records compliance verification decision and executes bond outcome.

**Parameters:**
- `bond-id`: Identifier of bond to verify
- `verification-result`: Pass (1) or fail (2)
- `verification-notes`: Explanation of decision (max 500 characters)
- `evidence-hash`: Hash of supporting evidence (32 bytes)

**Authorization:** Authorized customs officials only

**Returns:** `(ok true)` on success

**Effects:**
- Updates bond verification status
- Creates verification audit record
- Automatically releases bond if passed
- Automatically forfeits bond if failed

#### process-expired-bond

Processes bonds that have passed their expiration deadline without verification.

**Parameters:**
- `bond-id`: Identifier of expired bond

**Authorization:** Contract administrator or authorized officials

**Returns:** `(ok true)` on success

**Effects:**
- Marks bond as failed and forfeited
- Only works on active bonds past expiration

## Read-Only Functions

### get-bond-info

Returns complete information about a specific bond.

**Parameters:**
- `bond-id`: Bond identifier

**Returns:** `(ok (optional bond-data))`

### get-verification-info

Returns verification record for a bond.

**Parameters:**
- `bond-id`: Bond identifier

**Returns:** `(ok (optional verification-data))`

### get-active-bond-count

Returns the total number of currently active bonds.

**Returns:** `uint` count of active bonds

### get-next-bond-id

Returns the next bond identifier that will be assigned.

**Returns:** `uint` next bond ID

### get-contract-balance

Returns total STX balance held by the contract.

**Returns:** `uint` balance in microSTX

### is-bond-expired

Checks whether a bond has passed its expiration deadline.

**Parameters:**
- `bond-id`: Bond identifier

**Returns:** `(ok bool)` true if expired and active

### is-authorized-official

Checks if a principal is an authorized customs official.

**Parameters:**
- `official`: Principal address to check

**Returns:** `bool` authorization status

## Data Structures

### Bond Record

```clarity
{
  importer: principal,
  amount: uint,
  status: uint,
  created-at: uint,
  expires-at: uint,
  verification-status: uint,
  declaration-hash: (buff 32),
  release-conditions: (string-utf8 500)
}
```

### Verification Record

```clarity
{
  verified-by: principal,
  verified-at: uint,
  notes: (string-utf8 500),
  evidence-hash: (buff 32)
}
```

### Official Authorization Record

```clarity
{
  authorized: bool,
  authorized-at: uint
}
```

## Error Codes

- `ERR-UNAUTHORIZED-ACCESS (u100)`: Caller lacks required permissions
- `ERR-BOND-NOT-FOUND (u101)`: Bond ID does not exist
- `ERR-BOND-ALREADY-EXISTS (u102)`: Bond ID already in use
- `ERR-INSUFFICIENT-BOND-AMOUNT (u103)`: Insufficient funds for operation
- `ERR-BOND-NOT-ACTIVE (u104)`: Bond is not in active status
- `ERR-BOND-ALREADY-RELEASED (u105)`: Bond was already released
- `ERR-BOND-ALREADY-FORFEITED (u106)`: Bond was already forfeited
- `ERR-INVALID-COMPLIANCE-STATUS (u107)`: Invalid verification status provided
- `ERR-COMPLIANCE-PERIOD-EXPIRED (u108)`: Operation blocked due to expiration
- `ERR-INVALID-BOND-AMOUNT (u109)`: Amount outside acceptable range
- `ERR-TRANSFER-FAILED (u110)`: STX transfer operation failed
- `ERR-INVALID-INPUT (u111)`: Invalid parameter provided
- `ERR-ZERO-AMOUNT (u112)`: Amount cannot be zero

## Usage Example

### Creating a Bond

```clarity
(contract-call? .trade-bond-escrow create-bond
  u5000000          ;; 5 STX bond amount
  u53000            ;; Expires at block 53000
  0x1234...         ;; Declaration hash
  u"Standard import compliance requirements")
```

### Verifying Compliance

```clarity
(contract-call? .trade-bond-escrow verify-compliance
  u1                ;; Bond ID
  u1                ;; Passed verification
  u"All documentation verified and in order"
  0x5678...)        ;; Evidence hash
```

### Processing Expired Bond

```clarity
(contract-call? .trade-bond-escrow process-expired-bond u1)
```