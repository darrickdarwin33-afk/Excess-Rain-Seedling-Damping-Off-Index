;; Hydro Oracle Contract
;; Manages rainfall bursts, runoff indices, and soil saturation proxy data
;; Provides hydrological parameter tracking for parametric insurance system

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-unauthorized-oracle (err u101))
(define-constant err-invalid-timestamp (err u102))
(define-constant err-invalid-intensity (err u103))
(define-constant err-invalid-duration (err u104))
(define-constant err-location-not-found (err u105))
(define-constant err-event-not-found (err u106))
(define-constant err-invalid-saturation (err u107))

;; Data Variables
(define-data-var event-nonce uint u0)
(define-data-var runoff-coefficient uint u65) ;; percentage (0-100)
(define-data-var infiltration-capacity uint u20) ;; mm/hour

;; Data Maps

;; Authorized oracles who can submit weather data
(define-map authorized-oracles principal bool)

;; Rainfall events indexed by event-id
(define-map rainfall-events
  uint
  {
    location-id: (string-ascii 50),
    timestamp: uint,
    intensity: uint, ;; mm/hour
    duration: uint, ;; hours
    total-rainfall: uint, ;; mm
    oracle: principal,
    recorded-at: uint
  }
)

;; Runoff index by location and timestamp
(define-map runoff-data
  { location-id: (string-ascii 50), timestamp: uint }
  {
    runoff-index: uint, ;; percentage of rainfall becoming runoff
    excess-rainfall: uint, ;; mm
    calculated-at: uint
  }
)

;; Soil saturation proxy by location
(define-map saturation-levels
  (string-ascii 50)
  {
    saturation-percentage: uint, ;; 0-100
    last-updated: uint,
    cumulative-rainfall-7d: uint, ;; mm over last 7 days
    status: (string-ascii 20) ;; "normal", "saturated", "critical"
  }
)

;; Location-specific rainfall history (last 10 events per location)
(define-map location-event-history
  { location-id: (string-ascii 50), index: uint }
  uint ;; event-id
)

(define-map location-event-count
  (string-ascii 50)
  uint
)

;; Read-only functions

(define-read-only (get-rainfall-event (event-id uint))
  (map-get? rainfall-events event-id)
)

(define-read-only (get-runoff-data (location-id (string-ascii 50)) (timestamp uint))
  (map-get? runoff-data { location-id: location-id, timestamp: timestamp })
)

(define-read-only (get-saturation-level (location-id (string-ascii 50)))
  (map-get? saturation-levels location-id)
)

(define-read-only (is-authorized-oracle (oracle principal))
  (default-to false (map-get? authorized-oracles oracle))
)

(define-read-only (get-event-nonce)
  (var-get event-nonce)
)

(define-read-only (get-runoff-coefficient)
  (var-get runoff-coefficient)
)

(define-read-only (get-infiltration-capacity)
  (var-get infiltration-capacity)
)

(define-read-only (get-location-event-count (location-id (string-ascii 50)))
  (default-to u0 (map-get? location-event-count location-id))
)

(define-read-only (get-location-event-history (location-id (string-ascii 50)) (index uint))
  (map-get? location-event-history { location-id: location-id, index: index })
)

;; Calculate runoff index based on rainfall intensity and soil conditions
(define-read-only (calculate-runoff-index (intensity uint) (saturation uint))
  (let
    (
      (infiltration (var-get infiltration-capacity))
      (excess (if (> intensity infiltration) (- intensity infiltration) u0))
      (saturation-factor (/ (* saturation u100) u100))
      (runoff-index (+ (/ (* excess u100) intensity) saturation-factor))
    )
    (if (> runoff-index u100) u100 runoff-index)
  )
)

;; Public functions

;; Owner function to authorize oracle
(define-public (authorize-oracle (oracle principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set authorized-oracles oracle true))
  )
)

;; Owner function to revoke oracle authorization
(define-public (revoke-oracle (oracle principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-delete authorized-oracles oracle))
  )
)

;; Owner function to update runoff coefficient
(define-public (set-runoff-coefficient (new-coefficient uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-coefficient u100) err-invalid-saturation)
    (ok (var-set runoff-coefficient new-coefficient))
  )
)

;; Owner function to update infiltration capacity
(define-public (set-infiltration-capacity (new-capacity uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (var-set infiltration-capacity new-capacity))
  )
)

;; Record rainfall event (oracle only)
(define-public (record-rainfall-event 
    (location-id (string-ascii 50))
    (timestamp uint)
    (intensity uint)
    (duration uint)
  )
  (let
    (
      (event-id (+ (var-get event-nonce) u1))
      (total-rainfall (* intensity duration))
    )
    (asserts! (is-authorized-oracle tx-sender) err-unauthorized-oracle)
    (asserts! (> timestamp u0) err-invalid-timestamp)
    (asserts! (> intensity u0) err-invalid-intensity)
    (asserts! (> duration u0) err-invalid-duration)
    
    ;; Store rainfall event
    (map-set rainfall-events event-id {
      location-id: location-id,
      timestamp: timestamp,
      intensity: intensity,
      duration: duration,
      total-rainfall: total-rainfall,
      oracle: tx-sender,
      recorded-at: stacks-block-height
    })
    
    ;; Update location event history
    (let
      (
        (event-count (get-location-event-count location-id))
        (history-index (mod event-count u10))
      )
      (map-set location-event-history 
        { location-id: location-id, index: history-index }
        event-id
      )
      (map-set location-event-count location-id (+ event-count u1))
    )
    
    ;; Increment nonce
    (var-set event-nonce event-id)
    
    (ok event-id)
  )
)

;; Calculate and store runoff data (oracle only)
(define-public (record-runoff-data
    (location-id (string-ascii 50))
    (timestamp uint)
    (rainfall-amount uint)
  )
  (let
    (
      (saturation-data (unwrap! (get-saturation-level location-id) err-location-not-found))
      (saturation-pct (get saturation-percentage saturation-data))
      (runoff-index (calculate-runoff-index rainfall-amount saturation-pct))
      (excess-rainfall (/ (* rainfall-amount runoff-index) u100))
    )
    (asserts! (is-authorized-oracle tx-sender) err-unauthorized-oracle)
    (asserts! (> timestamp u0) err-invalid-timestamp)
    
    (map-set runoff-data
      { location-id: location-id, timestamp: timestamp }
      {
        runoff-index: runoff-index,
        excess-rainfall: excess-rainfall,
        calculated-at: stacks-block-height
      }
    )
    
    (ok runoff-index)
  )
)

;; Update soil saturation level (oracle only)
(define-public (update-saturation-level
    (location-id (string-ascii 50))
    (saturation-pct uint)
    (cumulative-7d uint)
  )
  (let
    (
      (status (if (>= saturation-pct u90) 
                  "critical" 
                  (if (>= saturation-pct u70) "saturated" "normal")))
    )
    (asserts! (is-authorized-oracle tx-sender) err-unauthorized-oracle)
    (asserts! (<= saturation-pct u100) err-invalid-saturation)
    
    (map-set saturation-levels location-id {
      saturation-percentage: saturation-pct,
      last-updated: stacks-block-height,
      cumulative-rainfall-7d: cumulative-7d,
      status: status
    })
    
    (ok true)
  )
)

;; Initialize location saturation data
(define-public (initialize-location (location-id (string-ascii 50)))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set saturation-levels location-id {
      saturation-percentage: u0,
      last-updated: stacks-block-height,
      cumulative-rainfall-7d: u0,
      status: "normal"
    })
    
    (map-set location-event-count location-id u0)
    
    (ok true)
  )
)

;; Initialize contract with owner as first authorized oracle
(begin
  (map-set authorized-oracles contract-owner true)
)

;; title: hydro-oracle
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

