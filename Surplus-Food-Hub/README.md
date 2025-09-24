# Decentralized Food Sharing Network Smart Contract

A blockchain-based smart contract built on Stacks that facilitates the coordination of surplus food distribution between food providers (restaurants, grocery stores, etc.) and recipients (food banks, shelters, individuals in need).

## Overview

This smart contract creates a decentralized platform for reducing food waste by connecting food providers with surplus inventory to recipients who need it. The system includes reputation management, provider verification, and automated distribution tracking.

## Features

- **Food Listing Management**: Providers can list surplus food with descriptions, quantities, expiry times, and locations
- **Claim System**: Recipients can claim available food items based on reputation scores
- **Distribution Confirmation**: Providers confirm successful food handoffs
- **Reputation System**: Users earn reputation points for successful interactions
- **Provider Verification**: Admin-controlled verification system for trusted providers
- **Expiry Management**: Automatic handling of expired food listings
- **Statistical Tracking**: Comprehensive tracking of food distribution metrics

## Contract Architecture

### Data Structures

#### Food Listings
```clarity
{
    provider: principal,
    description: (string-ascii 500),
    quantity: uint,
    expiry-block: uint,
    location: (string-ascii 200),
    status: uint,
    created-block: uint
}
```

#### Food Claims
```clarity
{
    recipient: principal,
    claimed-block: uint,
    distributed-block: (optional uint)
}
```

#### User Reputation
```clarity
{
    score: uint,
    total-provided: uint,
    total-claimed: uint,
    total-distributed: uint
}
```

### Status Constants

- `FOOD-STATUS-AVAILABLE` (1): Food is available for claiming
- `FOOD-STATUS-CLAIMED` (2): Food has been claimed by a recipient
- `FOOD-STATUS-DISTRIBUTED` (3): Food has been successfully distributed
- `FOOD-STATUS-EXPIRED` (4): Food has expired and is no longer available

## Public Functions

### Food Management

#### `list-food`
```clarity
(list-food (description (string-ascii 500)) (quantity uint) (expiry-blocks uint) (location (string-ascii 200)))
```
Allows providers to list surplus food items.

**Parameters:**
- `description`: Description of the food item (max 500 characters)
- `quantity`: Quantity available
- `expiry-blocks`: Number of blocks until expiry
- `location`: Pickup location (max 200 characters)

**Returns:** Food ID on success

#### `claim-food`
```clarity
(claim-food (food-id uint))
```
Allows recipients to claim available food items.

**Requirements:**
- Food must be available and not expired
- Recipient must have minimum reputation score (50)
- Recipient cannot claim their own food
- Food must not be already claimed

#### `confirm-distribution`
```clarity
(confirm-distribution (food-id uint))
```
Confirms successful food distribution (called by provider).

**Effects:**
- Updates food status to distributed
- Increases reputation for both provider (+10) and recipient (+5)
- Updates distribution statistics

#### `mark-expired`
```clarity
(mark-expired (food-id uint))
```
Marks expired food as no longer available.

**Effects:**
- Updates food status to expired
- Slightly decreases provider reputation (-2)

### Administrative Functions

#### `verify-provider`
```clarity
(verify-provider (provider principal))
```
Verifies a food provider (contract owner only).

#### `remove-provider-verification`
```clarity
(remove-provider-verification (provider principal))
```
Removes provider verification status (contract owner only).

## Read-Only Functions

### Information Retrieval

- `get-food-listing(food-id)`: Returns food listing details
- `get-food-claim(food-id)`: Returns food claim information
- `get-user-reputation(user)`: Returns user reputation and statistics
- `is-provider-verified(provider)`: Checks provider verification status
- `get-total-food-distributed()`: Returns total distributed food count
- `get-next-food-id()`: Returns the next available food ID
- `get-contract-owner()`: Returns contract owner address
- `is-food-available(food-id)`: Checks if food is available for claiming
- `get-food-status(food-id)`: Returns current food status

## Reputation System

The contract implements a reputation-based system to ensure quality interactions:

### Initial Reputation
- New users start with a reputation score of 100

### Reputation Changes
- Successful distribution: Provider +10, Recipient +5
- Expired food: Provider -2
- Minimum reputation required to claim food: 50

### Reputation Components
- **Score**: Current reputation points
- **Total Provided**: Number of food items listed
- **Total Claimed**: Number of food items claimed
- **Total Distributed**: Number of successful distributions

## Error Codes

- `ERR-UNAUTHORIZED-ACCESS` (100): Unauthorized access attempt
- `ERR-INVALID-FOOD-ID` (101): Invalid or non-existent food ID
- `ERR-FOOD-NOT-AVAILABLE` (102): Food is not available for the requested action
- `ERR-ALREADY-CLAIMED` (103): Food has already been claimed
- `ERR-EXPIRED-FOOD` (104): Food has expired
- `ERR-INVALID-QUANTITY` (105): Invalid quantity specified
- `ERR-INSUFFICIENT-REPUTATION` (106): User lacks sufficient reputation
- `ERR-SELF-CLAIM-NOT-ALLOWED` (107): Users cannot claim their own food
- `ERR-INVALID-EXPIRY-TIME` (108): Invalid expiry time specified
- `ERR-EMPTY-DESCRIPTION` (109): Description cannot be empty
- `ERR-INVALID-LOCATION` (110): Invalid location specified

## Usage Examples

### Listing Food
```clarity
(contract-call? .food-sharing-contract list-food 
    "Fresh vegetables - carrots, lettuce, tomatoes" 
    u10 
    u144 
    "123 Main St, Downtown")
```

### Claiming Food
```clarity
(contract-call? .food-sharing-contract claim-food u1)
```

### Confirming Distribution
```clarity
(contract-call? .food-sharing-contract confirm-distribution u1)
```

### Checking Food Availability
```clarity
(contract-call? .food-sharing-contract is-food-available u1)
```

## Security Considerations

- Only verified providers should list food for quality assurance
- Reputation system prevents abuse by low-quality participants
- Time-based expiry prevents stale listings
- Self-claim prevention avoids manipulation
- Administrative functions are restricted to contract owner

## Deployment

1. Deploy the contract to the Stacks blockchain
2. The deployer becomes the contract owner with administrative privileges
3. Begin verifying trusted food providers
4. Food providers can start listing surplus food
5. Recipients can claim available food based on reputation