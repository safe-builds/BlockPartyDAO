;; title: BlockPartyDAO
;; version: 1.0.0
;; summary: Hyper-local democracy for neighborhood decisions
;; description: BlockPartyDAO powers neighborhood governance through resident
;;   proposals, voting, and HOA-alternative decision-making on-chain.

;; ============================================================================
;; CONSTANTS
;; ============================================================================

;; Contract deployer is the initial admin
(define-constant CONTRACT_OWNER tx-sender)

;; Error codes
(define-constant ERR_NOT_AUTHORIZED (err u1000))
(define-constant ERR_ALREADY_REGISTERED (err u1001))
(define-constant ERR_NOT_REGISTERED (err u1002))
(define-constant ERR_PROPOSAL_NOT_FOUND (err u1003))
(define-constant ERR_VOTING_CLOSED (err u1004))
(define-constant ERR_ALREADY_VOTED (err u1005))
(define-constant ERR_VOTING_STILL_OPEN (err u1006))
(define-constant ERR_INVALID_INPUT (err u1007))
(define-constant ERR_PROPOSAL_ALREADY_FINALIZED (err u1008))
(define-constant ERR_INSUFFICIENT_FUNDS (err u1009))
(define-constant ERR_TREASURY_TRANSFER_FAILED (err u1010))

;; Proposal status values
(define-constant STATUS_ACTIVE u1)
(define-constant STATUS_PASSED u2)
(define-constant STATUS_REJECTED u3)

;; Governance parameters
(define-constant VOTING_PERIOD u144) ;; ~1 day in blocks (10 min/block)
(define-constant QUORUM_PERCENT u20) ;; 20% of residents must vote
(define-constant PROPOSAL_COST u1000000) ;; 1 STX to submit a proposal (spam prevention)

;; ============================================================================
;; DATA VARIABLES
;; ============================================================================

(define-data-var proposal-count uint u0)
(define-data-var resident-count uint u0)
(define-data-var dao-name (string-ascii 64) "BlockPartyDAO")
(define-data-var dao-description (string-utf8 256) u"Neighborhood governance for the people, by the people.")

;; ============================================================================
;; DATA MAPS
;; ============================================================================

;; Registered residents (verified neighbors)
(define-map residents
  principal
  {
    name: (string-ascii 64),
    registered-at: uint,
    is-active: bool
  }
)

;; Proposals submitted by residents
(define-map proposals
  uint
  {
    proposer: principal,
    title: (string-ascii 128),
    description: (string-utf8 512),
    category: (string-ascii 32),
    created-at: uint,
    end-block: uint,
    votes-for: uint,
    votes-against: uint,
    status: uint,
    stx-requested: uint
  }
)

;; Track individual votes per proposal
(define-map votes
  { proposal-id: uint, voter: principal }
  { vote: bool }
)

;; Admin / delegate roles
(define-map admins principal bool)

;; ============================================================================
;; INITIALIZATION
;; ============================================================================

;; Set deployer as admin
(map-set admins CONTRACT_OWNER true)

;; ============================================================================
;; PRIVATE FUNCTIONS
;; ============================================================================

;; Check if caller is an admin
(define-private (is-admin (caller principal))
  (default-to false (map-get? admins caller))
)

;; Check if caller is a registered active resident
(define-private (is-active-resident (caller principal))
  (match (map-get? residents caller)
    resident (get is-active resident)
    false
  )
)

;; ============================================================================
;; PUBLIC FUNCTIONS - Resident Management
;; ============================================================================

;; Register a new resident (admin only)
(define-public (register-resident (who principal) (name (string-ascii 64)))
  (begin
    (asserts! (is-admin tx-sender) ERR_NOT_AUTHORIZED)
    (asserts! (> (len name) u0) ERR_INVALID_INPUT)
    (asserts! (is-none (map-get? residents who)) ERR_ALREADY_REGISTERED)
    (map-set residents who {
      name: name,
      registered-at: stacks-block-height,
      is-active: true
    })
    (var-set resident-count (+ (var-get resident-count) u1))
    (ok true)
  )
)

;; Deactivate a resident (admin only)
(define-public (deactivate-resident (who principal))
  (let
    (
      (resident (unwrap! (map-get? residents who) ERR_NOT_REGISTERED))
    )
    (asserts! (is-admin tx-sender) ERR_NOT_AUTHORIZED)
    (asserts! (get is-active resident) ERR_NOT_REGISTERED)
    (map-set residents who (merge resident { is-active: false }))
    (var-set resident-count (- (var-get resident-count) u1))
    (ok true)
  )
)

;; Add a new admin (owner only)
(define-public (add-admin (who principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (map-set admins who true)
    (ok true)
  )
)

;; Remove an admin (owner only, cannot remove self)
(define-public (remove-admin (who principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (asserts! (not (is-eq who CONTRACT_OWNER)) ERR_NOT_AUTHORIZED)
    (map-delete admins who)
    (ok true)
  )
)

;; ============================================================================
;; PUBLIC FUNCTIONS - Proposals
;; ============================================================================

;; Submit a new proposal (registered residents only, costs STX to prevent spam)
(define-public (submit-proposal
    (title (string-ascii 128))
    (description (string-utf8 512))
    (category (string-ascii 32))
    (stx-requested uint)
  )
  (let
    (
      (new-id (+ (var-get proposal-count) u1))
    )
    (asserts! (is-active-resident tx-sender) ERR_NOT_AUTHORIZED)
    (asserts! (> (len title) u0) ERR_INVALID_INPUT)
    (asserts! (> (len description) u0) ERR_INVALID_INPUT)
    ;; Transfer proposal fee to contract treasury
    (try! (stx-transfer? PROPOSAL_COST tx-sender (as-contract tx-sender)))
    ;; Store proposal
    (map-set proposals new-id {
      proposer: tx-sender,
      title: title,
      description: description,
      category: category,
      created-at: stacks-block-height,
      end-block: (+ stacks-block-height VOTING_PERIOD),
      votes-for: u0,
      votes-against: u0,
      status: STATUS_ACTIVE,
      stx-requested: stx-requested
    })
    (var-set proposal-count new-id)
    (ok new-id)
  )
)

;; ============================================================================
;; PUBLIC FUNCTIONS - Voting
;; ============================================================================

;; Cast a vote on an active proposal
(define-public (vote (proposal-id uint) (vote-for bool))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) ERR_PROPOSAL_NOT_FOUND))
    )
    ;; Must be active resident
    (asserts! (is-active-resident tx-sender) ERR_NOT_AUTHORIZED)
    ;; Proposal must still be active
    (asserts! (is-eq (get status proposal) STATUS_ACTIVE) ERR_VOTING_CLOSED)
    ;; Voting window must be open
    (asserts! (<= stacks-block-height (get end-block proposal)) ERR_VOTING_CLOSED)
    ;; Cannot vote twice
    (asserts! (is-none (map-get? votes { proposal-id: proposal-id, voter: tx-sender })) ERR_ALREADY_VOTED)
    ;; Record the vote
    (map-set votes { proposal-id: proposal-id, voter: tx-sender } { vote: vote-for })
    ;; Update tallies
    (map-set proposals proposal-id
      (if vote-for
        (merge proposal { votes-for: (+ (get votes-for proposal) u1) })
        (merge proposal { votes-against: (+ (get votes-against proposal) u1) })
      )
    )
    (ok true)
  )
)

;; ============================================================================
;; PUBLIC FUNCTIONS - Finalization
;; ============================================================================

;; Finalize a proposal after voting ends
(define-public (finalize-proposal (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) ERR_PROPOSAL_NOT_FOUND))
      (total-votes (+ (get votes-for proposal) (get votes-against proposal)))
      (current-residents (var-get resident-count))
      (quorum-met (>= (* total-votes u100) (* current-residents QUORUM_PERCENT)))
      (majority-for (> (get votes-for proposal) (get votes-against proposal)))
      (passed (and quorum-met majority-for))
    )
    ;; Must be past the end block
    (asserts! (> stacks-block-height (get end-block proposal)) ERR_VOTING_STILL_OPEN)
    ;; Must still be in active status
    (asserts! (is-eq (get status proposal) STATUS_ACTIVE) ERR_PROPOSAL_ALREADY_FINALIZED)
    ;; Update status
    (map-set proposals proposal-id
      (merge proposal {
        status: (if passed STATUS_PASSED STATUS_REJECTED)
      })
    )
    ;; If passed and STX requested, send from treasury
    (if (and passed (> (get stx-requested proposal) u0))
      (match (as-contract (stx-transfer? (get stx-requested proposal) tx-sender (get proposer proposal)))
        success (ok passed)
        error ERR_TREASURY_TRANSFER_FAILED
      )
      (ok passed)
    )
  )
)

;; ============================================================================
;; PUBLIC FUNCTIONS - Treasury
;; ============================================================================

;; Donate STX to the DAO treasury
(define-public (donate (amount uint))
  (begin
    (asserts! (> amount u0) ERR_INVALID_INPUT)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (ok true)
  )
)

;; ============================================================================
;; READ-ONLY FUNCTIONS
;; ============================================================================

;; Get proposal details
(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals proposal-id)
)

;; Get total proposal count
(define-read-only (get-proposal-count)
  (var-get proposal-count)
)

;; Get resident info
(define-read-only (get-resident (who principal))
  (map-get? residents who)
)

;; Get total active residents
(define-read-only (get-resident-count)
  (var-get resident-count)
)

;; Check if someone has voted on a proposal
(define-read-only (get-vote (proposal-id uint) (voter principal))
  (map-get? votes { proposal-id: proposal-id, voter: voter })
)

;; Check admin status
(define-read-only (is-dao-admin (who principal))
  (is-admin who)
)

;; Get DAO metadata
(define-read-only (get-dao-info)
  {
    name: (var-get dao-name),
    description: (var-get dao-description),
    total-proposals: (var-get proposal-count),
    total-residents: (var-get resident-count)
  }
)

;; Get treasury balance
(define-read-only (get-treasury-balance)
  (stx-get-balance (as-contract tx-sender))
)

;; Check if a proposal's voting window is still open
(define-read-only (is-voting-open (proposal-id uint))
  (match (map-get? proposals proposal-id)
    proposal (and
      (is-eq (get status proposal) STATUS_ACTIVE)
      (<= stacks-block-height (get end-block proposal))
    )
    false
  )
)

;; Get vote tally for a proposal
(define-read-only (get-vote-tally (proposal-id uint))
  (match (map-get? proposals proposal-id)
    proposal (some {
      votes-for: (get votes-for proposal),
      votes-against: (get votes-against proposal),
      total: (+ (get votes-for proposal) (get votes-against proposal)),
      status: (get status proposal)
    })
    none
  )
)
