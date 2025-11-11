;; Mortality Payouts Contract
;; Manages policy creation, premium collection, and automated payout execution
;; Based on wet-spell severity exceeding calibrated thresholds

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u300))
(define-constant err-unauthorized (err u301))
(define-constant err-policy-not-found (err u302))
(define-constant err-policy-exists (err u303))
(define-constant err-invalid-amount (err u304))
(define-constant err-insufficient-payment (err u305))
(define-constant err-policy-not-active (err u306))
(define-constant err-payout-already-processed (err u307))
(define-constant err-threshold-not-exceeded (err u308))
(define-constant err-window-not-active (err u309))
(define-constant err-transfer-failed (err u310))
(define-constant err-invalid-threshold (err u311))
(define-constant err-farm-not-found (err u312))

;; Policy status constants
(define-constant status-pending "pending")
(define-constant status-active "active")
(define-constant status-claimed "claimed")
(define-constant status-expired "expired")
(define-constant status-cancelled "cancelled")

;; Data Variables
(define-data-var policy-nonce uint u0)
(define-data-var total-premiums-collected uint u0)
(define-data-var total-payouts-made uint u0)
(define-data-var min-coverage-amount uint u1000000) ;; 1 STX in microSTX
(define-data-var max-coverage-amount uint u1000000000) ;; 1000 STX
(define-data-var default-premium-rate uint u5) ;; 5% of coverage

;; Data Maps

;; Policy registry
(define-map policies
  uint
  {
    farm-id: uint,
    policy-holder: principal,
    season: (string-ascii 20),
    coverage-amount: uint,
    premium-paid: uint,
    wet-spell-threshold: uint, ;; mm of cumulative rainfall
    saturation-threshold: uint, ;; percentage
    created-at: uint,
    expiry-block: uint,
    status: (string-ascii 20),
    payout-processed: bool,
    payout-amount: uint
  }
)

;; Farm to policy mapping
(define-map farm-policies
  { farm-id: uint, season: (string-ascii 20) }
  uint ;; policy-id
)

;; Policy holder's policy list
(define-map holder-policies
  { holder: principal, index: uint }
  uint ;; policy-id
)

(define-map holder-policy-count
  principal
  uint
)

;; Claims tracking
(define-map claims
  uint ;; policy-id
  {
    claimed-at: uint,
    rainfall-recorded: uint,
    saturation-recorded: uint,
    severity-index: uint,
    payout-amount: uint,
    processed-by: principal
  }
)

;; Authorized claim processors
(define-map authorized-processors
  principal
  bool
)

;; Fund escrow tracking
(define-map escrow-balance
  uint ;; policy-id
  uint ;; amount
)

;; Read-only functions

(define-read-only (get-policy (policy-id uint))
  (map-get? policies policy-id)
)

(define-read-only (get-farm-policy (farm-id uint) (season (string-ascii 20)))
  (map-get? farm-policies { farm-id: farm-id, season: season })
)

(define-read-only (get-holder-policy-count (holder principal))
  (default-to u0 (map-get? holder-policy-count holder))
)

(define-read-only (get-holder-policy (holder principal) (index uint))
  (map-get? holder-policies { holder: holder, index: index })
)

(define-read-only (get-claim (policy-id uint))
  (map-get? claims policy-id)
)

(define-read-only (get-policy-nonce)
  (var-get policy-nonce)
)

(define-read-only (get-total-premiums-collected)
  (var-get total-premiums-collected)
)

(define-read-only (get-total-payouts-made)
  (var-get total-payouts-made)
)

(define-read-only (is-authorized-processor (processor principal))
  (default-to false (map-get? authorized-processors processor))
)

(define-read-only (get-min-coverage-amount)
  (var-get min-coverage-amount)
)

(define-read-only (get-max-coverage-amount)
  (var-get max-coverage-amount)
)

(define-read-only (get-default-premium-rate)
  (var-get default-premium-rate)
)

;; Calculate premium based on coverage and risk factors
(define-read-only (calculate-premium (coverage-amount uint) (risk-multiplier uint))
  (let
    (
      (base-premium (/ (* coverage-amount (var-get default-premium-rate)) u100))
      (adjusted-premium (/ (* base-premium risk-multiplier) u100))
    )
    adjusted-premium
  )
)

;; Calculate payout amount based on severity
(define-read-only (calculate-payout-amount (coverage-amount uint) (severity-index uint))
  (let
    (
      (max-payout coverage-amount)
      (calculated-payout (/ (* coverage-amount severity-index) u100))
    )
    (if (> calculated-payout max-payout) max-payout calculated-payout)
  )
)

;; Check if policy is active and valid
(define-read-only (is-policy-active (policy-id uint))
  (match (get-policy policy-id)
    policy-data
      (and 
        (is-eq (get status policy-data) status-active)
        (> (get expiry-block policy-data) stacks-block-height)
        (not (get payout-processed policy-data))
      )
    false
  )
)

;; Public functions

;; Owner functions
(define-public (authorize-processor (processor principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set authorized-processors processor true))
  )
)

(define-public (revoke-processor (processor principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-delete authorized-processors processor))
  )
)

(define-public (set-coverage-limits (min-amount uint) (max-amount uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (< min-amount max-amount) err-invalid-amount)
    (var-set min-coverage-amount min-amount)
    (var-set max-coverage-amount max-amount)
    (ok true)
  )
)

(define-public (set-premium-rate (new-rate uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-rate u100) err-invalid-amount)
    (ok (var-set default-premium-rate new-rate))
  )
)

;; Create new policy
(define-public (create-policy
    (farm-id uint)
    (season (string-ascii 20))
    (coverage-amount uint)
    (wet-spell-threshold uint)
    (saturation-threshold uint)
    (duration-blocks uint)
  )
  (let
    (
      (policy-id (+ (var-get policy-nonce) u1))
      (premium (calculate-premium coverage-amount u100))
      (holder-count (get-holder-policy-count tx-sender))
      (expiry-block (+ stacks-block-height duration-blocks))
    )
    ;; Validate coverage amount
    (asserts! (>= coverage-amount (var-get min-coverage-amount)) err-invalid-amount)
    (asserts! (<= coverage-amount (var-get max-coverage-amount)) err-invalid-amount)
    
    ;; Validate thresholds
    (asserts! (> wet-spell-threshold u0) err-invalid-threshold)
    (asserts! (<= saturation-threshold u100) err-invalid-threshold)
    
    ;; Check if policy already exists for this farm/season
    (asserts! (is-none (get-farm-policy farm-id season)) err-policy-exists)
    
    ;; Create policy
    (map-set policies policy-id {
      farm-id: farm-id,
      policy-holder: tx-sender,
      season: season,
      coverage-amount: coverage-amount,
      premium-paid: premium,
      wet-spell-threshold: wet-spell-threshold,
      saturation-threshold: saturation-threshold,
      created-at: stacks-block-height,
      expiry-block: expiry-block,
      status: status-pending,
      payout-processed: false,
      payout-amount: u0
    })
    
    ;; Update mappings
    (map-set farm-policies { farm-id: farm-id, season: season } policy-id)
    (map-set holder-policies { holder: tx-sender, index: holder-count } policy-id)
    (map-set holder-policy-count tx-sender (+ holder-count u1))
    
    ;; Increment nonce
    (var-set policy-nonce policy-id)
    
    (ok { policy-id: policy-id, premium-due: premium })
  )
)

;; Pay premium and activate policy
(define-public (pay-premium (policy-id uint))
  (let
    (
      (policy-data (unwrap! (get-policy policy-id) err-policy-not-found))
      (premium (get premium-paid policy-data))
    )
    ;; Verify caller is policy holder
    (asserts! (is-eq tx-sender (get policy-holder policy-data)) err-unauthorized)
    
    ;; Verify policy is pending
    (asserts! (is-eq (get status policy-data) status-pending) err-policy-not-active)
    
    ;; Transfer premium to contract
    (unwrap! (stx-transfer? premium tx-sender (as-contract tx-sender)) err-transfer-failed)
    
    ;; Update policy status
    (map-set policies policy-id (merge policy-data { status: status-active }))
    
    ;; Update escrow balance
    (map-set escrow-balance policy-id premium)
    
    ;; Update total premiums
    (var-set total-premiums-collected (+ (var-get total-premiums-collected) premium))
    
    (ok true)
  )
)

;; Process claim and execute payout
(define-public (process-claim
    (policy-id uint)
    (rainfall-recorded uint)
    (saturation-recorded uint)
  )
  (let
    (
      (policy-data (unwrap! (get-policy policy-id) err-policy-not-found))
      (wet-threshold (get wet-spell-threshold policy-data))
      (sat-threshold (get saturation-threshold policy-data))
      (coverage (get coverage-amount policy-data))
      (policy-holder (get policy-holder policy-data))
      ;; Calculate severity index (0-100)
      (rainfall-severity (if (> rainfall-recorded wet-threshold)
                            (let ((calc (/ (* (- rainfall-recorded wet-threshold) u100) wet-threshold)))
                              (if (> calc u100) u100 calc))
                            u0))
      (saturation-severity (if (> saturation-recorded sat-threshold)
                              (let ((diff (- saturation-recorded sat-threshold)))
                                (if (> diff u100) u100 diff))
                              u0))
      (total-severity (/ (+ rainfall-severity saturation-severity) u2))
      (payout-amount (calculate-payout-amount coverage total-severity))
    )
    ;; Verify caller is authorized processor or owner
    (asserts! (or (is-eq tx-sender contract-owner) 
                  (is-authorized-processor tx-sender)) 
              err-unauthorized)
    
    ;; Verify policy is active
    (asserts! (is-policy-active policy-id) err-policy-not-active)
    
    ;; Verify thresholds exceeded
    (asserts! (or (>= rainfall-recorded wet-threshold) 
                  (>= saturation-recorded sat-threshold)) 
              err-threshold-not-exceeded)
    
    ;; Verify not already processed
    (asserts! (not (get payout-processed policy-data)) err-payout-already-processed)
    
    ;; Record claim
    (map-set claims policy-id {
      claimed-at: stacks-block-height,
      rainfall-recorded: rainfall-recorded,
      saturation-recorded: saturation-recorded,
      severity-index: total-severity,
      payout-amount: payout-amount,
      processed-by: tx-sender
    })
    
    ;; Update policy
    (map-set policies policy-id (merge policy-data {
      status: status-claimed,
      payout-processed: true,
      payout-amount: payout-amount
    }))
    
    ;; Execute payout
    (unwrap! (as-contract (stx-transfer? payout-amount tx-sender policy-holder)) err-transfer-failed)
    
    ;; Update total payouts
    (var-set total-payouts-made (+ (var-get total-payouts-made) payout-amount))
    
    (ok { payout-amount: payout-amount, severity-index: total-severity })
  )
)

;; Cancel policy (before activation or by owner)
(define-public (cancel-policy (policy-id uint))
  (let
    (
      (policy-data (unwrap! (get-policy policy-id) err-policy-not-found))
    )
    ;; Verify caller is policy holder or owner
    (asserts! (or (is-eq tx-sender (get policy-holder policy-data))
                  (is-eq tx-sender contract-owner))
              err-unauthorized)
    
    ;; Can only cancel pending policies
    (asserts! (is-eq (get status policy-data) status-pending) err-policy-not-active)
    
    ;; Update status
    (map-set policies policy-id (merge policy-data { status: status-cancelled }))
    
    (ok true)
  )
)

;; Expire policy (called after expiry block)
(define-public (expire-policy (policy-id uint))
  (let
    (
      (policy-data (unwrap! (get-policy policy-id) err-policy-not-found))
    )
    ;; Verify policy has expired
    (asserts! (>= stacks-block-height (get expiry-block policy-data)) err-policy-not-active)
    
    ;; Verify not already processed
    (asserts! (not (get payout-processed policy-data)) err-payout-already-processed)
    
    ;; Update status
    (map-set policies policy-id (merge policy-data { status: status-expired }))
    
    (ok true)
  )
)

;; Initialize contract with owner as first processor
(begin
  (map-set authorized-processors contract-owner true)
)

;; title: mortality-payouts
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

