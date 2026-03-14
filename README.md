# BlockPartyDAO

Hyper-local democracy for neighborhood decisions. BlockPartyDAO powers neighborhood governance through resident proposals, voting, and HOA-alternative decision-making on-chain using Clarity smart contracts on the Stacks blockchain.

## Overview

BlockPartyDAO replaces traditional HOA structures with transparent, on-chain governance. Registered residents can submit proposals, vote on neighborhood decisions, and manage a shared treasury -- all without intermediaries. Every action is recorded on the Stacks blockchain, providing a permanent and auditable record of community decision-making.

## Features

- **Resident Registry** -- Admin-managed roster of verified neighborhood participants.
- **Proposal System** -- Residents submit proposals with a title, description, category, and optional STX funding request. A 1 STX fee prevents spam.
- **On-Chain Voting** -- One vote per resident per proposal. Voting windows last approximately one day (~144 blocks).
- **Quorum and Majority Rules** -- Proposals require 20% resident participation and a simple majority to pass.
- **Treasury Management** -- A shared DAO treasury funded by proposal fees and donations. Passed proposals with funding requests are paid out automatically upon finalization.
- **Role-Based Access Control** -- Contract owner appoints admins who manage resident registration. Only active residents can propose and vote.

## Governance Parameters

| Parameter | Value | Description |
|---|---|---|
| `VOTING_PERIOD` | 144 blocks | Approximately 1 day at ~10 minutes per block |
| `QUORUM_PERCENT` | 20% | Minimum percentage of residents that must vote |
| `PROPOSAL_COST` | 1,000,000 microSTX (1 STX) | Fee to submit a proposal, sent to the treasury |

## Contract Functions

### Resident Management

#### `register-resident`

Registers a new resident in the DAO. Admin only.

| Parameter | Type | Description |
|---|---|---|
| `who` | `principal` | The address of the resident to register |
| `name` | `string-ascii 64` | Display name for the resident |

Returns `(ok true)` on success.

#### `deactivate-resident`

Deactivates an existing resident, removing them from the active count. Admin only.

| Parameter | Type | Description |
|---|---|---|
| `who` | `principal` | The address of the resident to deactivate |

Returns `(ok true)` on success.

#### `add-admin`

Grants admin privileges to a principal. Contract owner only.

| Parameter | Type | Description |
|---|---|---|
| `who` | `principal` | The address to grant admin rights |

Returns `(ok true)` on success.

#### `remove-admin`

Revokes admin privileges from a principal. Contract owner only. The contract owner cannot remove themselves.

| Parameter | Type | Description |
|---|---|---|
| `who` | `principal` | The address to revoke admin rights from |

Returns `(ok true)` on success.

### Proposals

#### `submit-proposal`

Creates a new proposal for the neighborhood to vote on. Caller must be an active resident and pay the 1 STX proposal fee.

| Parameter | Type | Description |
|---|---|---|
| `title` | `string-ascii 128` | Short title for the proposal |
| `description` | `string-utf8 512` | Detailed description of the proposal |
| `category` | `string-ascii 32` | Category label (e.g., "infrastructure", "safety", "social") |
| `stx-requested` | `uint` | Amount of STX requested from the treasury (use `u0` for non-funding proposals) |

Returns `(ok uint)` with the new proposal ID on success.

### Voting

#### `vote`

Casts a vote on an active proposal. Caller must be an active resident and must not have already voted on the proposal. The proposal must be within its voting window.

| Parameter | Type | Description |
|---|---|---|
| `proposal-id` | `uint` | The ID of the proposal to vote on |
| `vote-for` | `bool` | `true` to vote in favor, `false` to vote against |

Returns `(ok true)` on success.

### Finalization

#### `finalize-proposal`

Finalizes a proposal after its voting window has closed. Anyone can call this function. The proposal is marked as passed or rejected based on quorum and majority rules. If the proposal passed and requested STX, the funds are automatically transferred from the treasury to the proposer.

| Parameter | Type | Description |
|---|---|---|
| `proposal-id` | `uint` | The ID of the proposal to finalize |

Returns `(ok bool)` where the boolean indicates whether the proposal passed.

### Treasury

#### `donate`

Sends STX to the DAO treasury. Anyone can call this function.

| Parameter | Type | Description |
|---|---|---|
| `amount` | `uint` | Amount of microSTX to donate |

Returns `(ok true)` on success.

### Read-Only Functions

| Function | Parameters | Returns | Description |
|---|---|---|---|
| `get-proposal` | `proposal-id: uint` | Proposal tuple or `none` | Returns full proposal details |
| `get-proposal-count` | -- | `uint` | Returns the total number of proposals submitted |
| `get-resident` | `who: principal` | Resident tuple or `none` | Returns resident registration details |
| `get-resident-count` | -- | `uint` | Returns the count of active residents |
| `get-vote` | `proposal-id: uint, voter: principal` | Vote tuple or `none` | Returns how a specific resident voted on a proposal |
| `is-dao-admin` | `who: principal` | `bool` | Returns whether an address has admin privileges |
| `get-dao-info` | -- | Tuple | Returns DAO name, description, proposal count, and resident count |
| `get-treasury-balance` | -- | `uint` | Returns the current STX balance of the DAO treasury |
| `is-voting-open` | `proposal-id: uint` | `bool` | Returns whether a proposal is still accepting votes |
| `get-vote-tally` | `proposal-id: uint` | Tally tuple or `none` | Returns votes for, votes against, total votes, and current status |

## Error Codes

| Code | Constant | Description |
|---|---|---|
| `u1000` | `ERR_NOT_AUTHORIZED` | Caller lacks required permissions |
| `u1001` | `ERR_ALREADY_REGISTERED` | Resident is already registered |
| `u1002` | `ERR_NOT_REGISTERED` | Address is not a registered or active resident |
| `u1003` | `ERR_PROPOSAL_NOT_FOUND` | No proposal exists with the given ID |
| `u1004` | `ERR_VOTING_CLOSED` | The voting window for this proposal has ended |
| `u1005` | `ERR_ALREADY_VOTED` | Caller has already voted on this proposal |
| `u1006` | `ERR_VOTING_STILL_OPEN` | Cannot finalize a proposal while voting is still open |
| `u1007` | `ERR_INVALID_INPUT` | Invalid input parameter (empty string, zero amount, etc.) |
| `u1008` | `ERR_PROPOSAL_ALREADY_FINALIZED` | Proposal has already been finalized |
| `u1009` | `ERR_INSUFFICIENT_FUNDS` | Insufficient STX balance for the operation |
| `u1010` | `ERR_TREASURY_TRANSFER_FAILED` | Treasury payout failed during proposal finalization |

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) v2.0 or later
- [Stacks CLI](https://docs.stacks.co/references/stacks-cli) (for mainnet/testnet deployment)

### Setup

1. Install Clarinet if you have not already:

```bash
brew install clarinet
```

Or download from the [Clarinet releases page](https://github.com/hirosystems/clarinet/releases).

2. Create a new Clarinet project:

```bash
clarinet new blockpartydao
cd blockpartydao
```

3. Add the contract to the project. Place the contract source in the `contracts` directory:

```bash
cp block-party-dao.clar contracts/block-party-dao.clar
```

4. Register the contract in `Clarinet.toml` under the `[contracts]` section:

```toml
[contracts.block-party-dao]
path = "contracts/block-party-dao.clar"
clarity_version = 2
epoch = 2.5
```

5. Validate the contract syntax:

```bash
clarinet check
```

### Testing

Run the interactive Clarinet console to test contract functions locally:

```bash
clarinet console
```

Example console session:

```clarity
;; Register a resident (as deployer/admin)
(contract-call? .block-party-dao register-resident 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM "Alice")

;; Submit a proposal (as Alice)
::set_tx_sender ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM
(contract-call? .block-party-dao submit-proposal "Fix the park fountain" u"The central park fountain has been broken for 3 months. This proposal requests funds for repair." "infrastructure" u5000000)

;; Vote on proposal 1
(contract-call? .block-party-dao vote u1 true)

;; Check the vote tally
(contract-call? .block-party-dao get-vote-tally u1)
```

Write unit tests in the `tests` directory using Vitest and the Clarinet SDK:

```bash
npm install
npm test
```

## Deployment

### Testnet

1. Configure your deployment plan in `settings/Testnet.toml` with your testnet wallet credentials.

2. Generate a deployment plan:

```bash
clarinet deployments generate --testnet
```

3. Apply the deployment:

```bash
clarinet deployments apply --testnet
```

### Mainnet

1. Configure `settings/Mainnet.toml` with your mainnet wallet. Ensure the wallet has enough STX to cover transaction fees.

2. Generate a deployment plan:

```bash
clarinet deployments generate --mainnet
```

3. Review the generated plan carefully, then apply:

```bash
clarinet deployments apply --mainnet
```

After deployment, interact with the contract through the [Stacks Explorer](https://explorer.stacks.co/) or any Stacks-compatible wallet.

## Architecture

```
Contract Owner (deployer)
    |
    +-- Admins (appointed by owner)
    |       |
    |       +-- Register / deactivate residents
    |
    +-- Residents (registered by admins)
            |
            +-- Submit proposals (1 STX fee)
            +-- Vote on active proposals
            +-- Donate to treasury
            |
            +-- Anyone can finalize expired proposals

Treasury
    |
    +-- Funded by proposal fees + donations
    +-- Disbursed automatically to passed proposals
```

## License

This project is open source. See the LICENSE file for details.