;; International Trade Bond Escrow Contract
;; Automated escrow system for customs bonds in cross-border trade operations
;; Manages bond deposits from importers with compliance-driven release or forfeiture logic

;; Authorization and validation error codes
(define-constant ERR-UNAUTHORIZED-ACCESS (err u100))
(define-constant ERR-BOND-NOT-FOUND (err u101))
(define-constant ERR-BOND-ALREADY-EXISTS (err u102))
(define-constant ERR-INSUFFICIENT-BOND-AMOUNT (err u103))
(define-constant ERR-BOND-NOT-ACTIVE (err u104))
(define-constant ERR-BOND-ALREADY-RELEASED (err u105))
(define-constant ERR-BOND-ALREADY-FORFEITED (err u106))
(define-constant ERR-INVALID-COMPLIANCE-STATUS (err u107))
(define-constant ERR-COMPLIANCE-PERIOD-EXPIRED (err u108))
(define-constant ERR-INVALID-BOND-AMOUNT (err u109))
(define-constant ERR-TRANSFER-FAILED (err u110))
(define-constant ERR-INVALID-INPUT (err u111))
(define-constant ERR-ZERO-AMOUNT (err u112))

;; Contract administrator with management privileges
(define-constant contract-admin tx-sender)

;; Bond lifecycle status codes
(define-constant status-active u1)
(define-constant status-released u2)
(define-constant status-forfeited u3)

;; Compliance verification states
(define-constant verification-pending u0)
(define-constant verification-passed u1)
(define-constant verification-failed u2)

;; Bond amount constraints in microSTX
(define-constant min-bond-amount u1000000)
(define-constant max-bond-amount u1000000000000)

;; Maximum compliance period in blocks (approximately 1 year)
(define-constant max-compliance-period u52560)

;; Core bond storage mapping
(define-map bonds
  { bond-id: uint }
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
)

;; Authorized customs officials registry
(define-map authorized-officials
  { official: principal }
  { authorized: bool, authorized-at: uint }
)

;; Compliance verification audit trail
(define-map verifications
  { bond-id: uint }
  {
    verified-by: principal,
    verified-at: uint,
    notes: (string-utf8 500),
    evidence-hash: (buff 32)
  }
)

;; Next available bond identifier
(define-data-var next-bond-id uint u1)

;; Count of currently active bonds
(define-data-var active-bonds uint u0)

;; Validates that address is not the burn address
(define-private (is-valid-principal (address principal))
  (not (is-eq address 'SP000000000000000000002Q6VF78))
)

;; Checks if bond amount is within acceptable limits
(define-private (is-valid-bond-amount (amount uint))
  (and (>= amount min-bond-amount) (<= amount max-bond-amount))
)

;; Verifies expiration is future and within max period
(define-private (is-valid-expiration (expiration-block uint))
  (and (> expiration-block block-height) 
       (<= (- expiration-block block-height) max-compliance-period))
)

;; Confirms verification status is valid
(define-private (is-valid-verification-status (status uint))
  (or (is-eq status verification-passed) (is-eq status verification-failed))
)

;; Checks hash contains actual data
(define-private (is-valid-hash (hash (buff 32)))
  (not (is-eq hash 0x0000000000000000000000000000000000000000000000000000000000000000))
)

;; Verifies string has content
(define-private (is-valid-string (text (string-utf8 500)))
  (> (len text) u0)
)

;; Retrieves bond data or returns error
(define-private (get-bond-data (bond-id uint))
  (ok (unwrap! (map-get? bonds { bond-id: bond-id }) ERR-BOND-NOT-FOUND))
)

;; Checks if official is authorized to verify compliance
(define-read-only (is-authorized-official (official principal))
  (default-to false (get authorized (map-get? authorized-officials { official: official })))
)

;; Authorizes a customs official for verification
(define-public (authorize-official (official principal))
  (begin
    (asserts! (is-eq tx-sender contract-admin) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-valid-principal official) ERR-INVALID-INPUT)
    (map-set authorized-officials 
      { official: official }
      { authorized: true, authorized-at: block-height }
    )
    (ok true)
  )
)

;; Removes authorization from customs official
(define-public (deauthorize-official (official principal))
  (begin
    (asserts! (is-eq tx-sender contract-admin) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-valid-principal official) ERR-INVALID-INPUT)
    (asserts! (is-authorized-official official) ERR-UNAUTHORIZED-ACCESS)
    (map-delete authorized-officials { official: official })
    (ok true)
  )
)

;; Creates new bond escrow with specified parameters
(define-public (create-bond 
  (amount uint)
  (expiration-block uint)
  (declaration-hash (buff 32))
  (conditions (string-utf8 500))
)
  (let
    (
      (bond-id (var-get next-bond-id))
    )
    (asserts! (is-valid-bond-amount amount) ERR-INVALID-BOND-AMOUNT)
    (asserts! (is-valid-expiration expiration-block) ERR-COMPLIANCE-PERIOD-EXPIRED)
    (asserts! (is-valid-hash declaration-hash) ERR-INVALID-INPUT)
    (asserts! (is-valid-string conditions) ERR-INVALID-INPUT)
    (asserts! (is-none (map-get? bonds { bond-id: bond-id })) ERR-BOND-ALREADY-EXISTS)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (map-set bonds
      { bond-id: bond-id }
      {
        importer: tx-sender,
        amount: amount,
        status: status-active,
        created-at: block-height,
        expires-at: expiration-block,
        verification-status: verification-pending,
        declaration-hash: declaration-hash,
        release-conditions: conditions
      }
    )
    (var-set next-bond-id (+ bond-id u1))
    (var-set active-bonds (+ (var-get active-bonds) u1))
    (ok bond-id)
  )
)

;; Records compliance verification and executes bond outcome
(define-public (verify-compliance 
  (bond-id uint)
  (verification-result uint)
  (verification-notes (string-utf8 500))
  (evidence-hash (buff 32))
)
  (let
    (
      (bond (unwrap! (get-bond-data bond-id) ERR-BOND-NOT-FOUND))
    )
    (asserts! (> bond-id u0) ERR-INVALID-INPUT)
    (asserts! (is-valid-verification-status verification-result) ERR-INVALID-COMPLIANCE-STATUS)
    (asserts! (is-valid-string verification-notes) ERR-INVALID-INPUT)
    (asserts! (is-valid-hash evidence-hash) ERR-INVALID-INPUT)
    (asserts! (is-authorized-official tx-sender) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-eq (get status bond) status-active) ERR-BOND-NOT-ACTIVE)
    (asserts! (<= block-height (get expires-at bond)) ERR-COMPLIANCE-PERIOD-EXPIRED)
    (map-set bonds
      { bond-id: bond-id }
      (merge bond { verification-status: verification-result })
    )
    (map-set verifications
      { bond-id: bond-id }
      {
        verified-by: tx-sender,
        verified-at: block-height,
        notes: verification-notes,
        evidence-hash: evidence-hash
      }
    )
    (if (is-eq verification-result verification-passed)
      (try! (release-bond bond-id))
      (try! (forfeit-bond bond-id))
    )
    (ok true)
  )
)

;; Releases bond funds back to importer after passing verification
(define-private (release-bond (bond-id uint))
  (let
    (
      (bond (unwrap! (get-bond-data bond-id) ERR-BOND-NOT-FOUND))
    )
    (asserts! (is-eq (get status bond) status-active) ERR-BOND-NOT-ACTIVE)
    (asserts! (is-eq (get verification-status bond) verification-passed) ERR-INVALID-COMPLIANCE-STATUS)
    (map-set bonds
      { bond-id: bond-id }
      (merge bond { status: status-released })
    )
    (try! (as-contract (stx-transfer? (get amount bond) tx-sender (get importer bond))))
    (var-set active-bonds (- (var-get active-bonds) u1))
    (ok true)
  )
)

;; Forfeits bond funds after failed verification
(define-private (forfeit-bond (bond-id uint))
  (let
    (
      (bond (unwrap! (get-bond-data bond-id) ERR-BOND-NOT-FOUND))
    )
    (asserts! (is-eq (get status bond) status-active) ERR-BOND-NOT-ACTIVE)
    (asserts! (is-eq (get verification-status bond) verification-failed) ERR-INVALID-COMPLIANCE-STATUS)
    (map-set bonds
      { bond-id: bond-id }
      (merge bond { status: status-forfeited })
    )
    (var-set active-bonds (- (var-get active-bonds) u1))
    (ok true)
  )
)

;; Processes expired bonds that missed compliance deadline
(define-public (process-expired-bond (bond-id uint))
  (let
    (
      (bond (unwrap! (get-bond-data bond-id) ERR-BOND-NOT-FOUND))
    )
    (asserts! (> bond-id u0) ERR-INVALID-INPUT)
    (asserts! 
      (or (is-eq tx-sender contract-admin)
          (is-authorized-official tx-sender))
      ERR-UNAUTHORIZED-ACCESS
    )
    (asserts! (is-eq (get status bond) status-active) ERR-BOND-NOT-ACTIVE)
    (asserts! (> block-height (get expires-at bond)) ERR-COMPLIANCE-PERIOD-EXPIRED)
    (map-set bonds
      { bond-id: bond-id }
      (merge bond { 
        verification-status: verification-failed,
        status: status-forfeited 
      })
    )
    (var-set active-bonds (- (var-get active-bonds) u1))
    (ok true)
  )
)

;; Withdraws forfeited funds from contract (admin only)
(define-public (withdraw-forfeited-funds (amount uint))
  (let
    (
      (contract-balance (stx-get-balance (as-contract tx-sender)))
    )
    (asserts! (> amount u0) ERR-ZERO-AMOUNT)
    (asserts! (<= amount contract-balance) ERR-INSUFFICIENT-BOND-AMOUNT)
    (asserts! (is-eq tx-sender contract-admin) ERR-UNAUTHORIZED-ACCESS)
    (try! (as-contract (stx-transfer? amount tx-sender contract-admin)))
    (ok true)
  )
)

;; Returns complete bond information
(define-read-only (get-bond-info (bond-id uint))
  (begin
    (asserts! (> bond-id u0) ERR-INVALID-INPUT)
    (ok (map-get? bonds { bond-id: bond-id }))
  )
)

;; Returns verification record for a bond
(define-read-only (get-verification-info (bond-id uint))
  (begin
    (asserts! (> bond-id u0) ERR-INVALID-INPUT)
    (ok (map-get? verifications { bond-id: bond-id }))
  )
)

;; Returns total number of active bonds
(define-read-only (get-active-bond-count)
  (var-get active-bonds)
)

;; Returns next bond identifier to be assigned
(define-read-only (get-next-bond-id)
  (var-get next-bond-id)
)

;; Returns total forfeited funds held by contract
(define-read-only (get-contract-balance)
  (stx-get-balance (as-contract tx-sender))
)

;; Checks if a bond has passed its expiration deadline
(define-read-only (is-bond-expired (bond-id uint))
  (begin
    (asserts! (> bond-id u0) ERR-INVALID-INPUT)
    (ok 
      (match (map-get? bonds { bond-id: bond-id })
        bond 
        (and 
          (is-eq (get status bond) status-active)
          (> block-height (get expires-at bond))
        )
        false
      )
    )
  )
)