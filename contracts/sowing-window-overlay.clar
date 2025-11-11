;; Sowing Window Overlay Contract
;; Manages farm registration, sowing dates, and emergence window tracking
;; Critical timing management for parametric insurance risk assessment

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-unauthorized (err u201))
(define-constant err-farm-not-found (err u202))
(define-constant err-farm-already-exists (err u203))
(define-constant err-invalid-date (err u204))
(define-constant err-invalid-location (err u205))
(define-constant err-window-not-active (err u206))
(define-constant err-invalid-window-duration (err u207))
(define-constant err-sowing-already-recorded (err u208))

;; Emergence window constants (in days)
(define-constant min-emergence-days u7)
(define-constant max-emergence-days u21)
(define-constant blocks-per-day u144) ;; Approximately 144 blocks per day (10 min blocks)

;; Data Variables
(define-data-var farm-nonce uint u0)
(define-data-var default-emergence-duration uint u14) ;; Default 14 days

;; Data Maps

;; Farm registry indexed by farm-id
(define-map farms
  uint
  {
    owner: principal,
    location-id: (string-ascii 50),
    latitude: (string-ascii 20),
    longitude: (string-ascii 20),
    farm-name: (string-ascii 100),
    registered-at: uint,
    active: bool
  }
)

;; Sowing events for each farm
(define-map sowing-events
  { farm-id: uint, season: (string-ascii 20) }
  {
    sowing-date: uint, ;; Block height when sowing occurred
    emergence-start: uint, ;; Block height when emergence window starts
    emergence-end: uint, ;; Block height when emergence window ends
    window-duration: uint, ;; Duration in days
    recorded-by: principal,
    recorded-at: uint,
    status: (string-ascii 20) ;; "pending", "active", "completed", "claimed"
  }
)

;; Map farmer principals to their farm IDs
(define-map farmer-farms
  { farmer: principal, index: uint }
  uint ;; farm-id
)

(define-map farmer-farm-count
  principal
  uint
)

;; Location to farm mapping
(define-map location-farms
  { location-id: (string-ascii 50), index: uint }
  uint ;; farm-id
)

(define-map location-farm-count
  (string-ascii 50)
  uint
)

;; Active emergence windows (for quick lookup)
(define-map active-windows
  uint ;; farm-id
  bool
)

;; Read-only functions

(define-read-only (get-farm (farm-id uint))
  (map-get? farms farm-id)
)

(define-read-only (get-sowing-event (farm-id uint) (season (string-ascii 20)))
  (map-get? sowing-events { farm-id: farm-id, season: season })
)

(define-read-only (get-farmer-farm-count (farmer principal))
  (default-to u0 (map-get? farmer-farm-count farmer))
)

(define-read-only (get-farmer-farm (farmer principal) (index uint))
  (map-get? farmer-farms { farmer: farmer, index: index })
)

(define-read-only (get-location-farm-count (location-id (string-ascii 50)))
  (default-to u0 (map-get? location-farm-count location-id))
)

(define-read-only (get-location-farm (location-id (string-ascii 50)) (index uint))
  (map-get? location-farms { location-id: location-id, index: index })
)

(define-read-only (get-farm-nonce)
  (var-get farm-nonce)
)

(define-read-only (is-window-active (farm-id uint))
  (default-to false (map-get? active-windows farm-id))
)

(define-read-only (get-default-emergence-duration)
  (var-get default-emergence-duration)
)

;; Check if current block is within emergence window
(define-read-only (check-emergence-window-status (farm-id uint) (season (string-ascii 20)))
  (match (get-sowing-event farm-id season)
    sowing-data
      (let
        (
          (window-start (get emergence-start sowing-data))
          (window-end (get emergence-end sowing-data))
        )
        (ok {
          is-active: (and (>= stacks-block-height window-start) (<= stacks-block-height window-end)),
          days-remaining: (/ (if (> window-end stacks-block-height) (- window-end stacks-block-height) u0) blocks-per-day),
          status: (get status sowing-data)
        })
      )
    err-farm-not-found
  )
)

;; Calculate blocks from days
(define-read-only (days-to-blocks (days uint))
  (* days blocks-per-day)
)

;; Public functions

;; Owner function to set default emergence duration
(define-public (set-default-emergence-duration (days uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (and (>= days min-emergence-days) (<= days max-emergence-days)) err-invalid-window-duration)
    (ok (var-set default-emergence-duration days))
  )
)

;; Register a new farm
(define-public (register-farm
    (location-id (string-ascii 50))
    (latitude (string-ascii 20))
    (longitude (string-ascii 20))
    (farm-name (string-ascii 100))
  )
  (let
    (
      (farm-id (+ (var-get farm-nonce) u1))
      (farmer-count (get-farmer-farm-count tx-sender))
      (location-count (get-location-farm-count location-id))
    )
    ;; Validate inputs
    (asserts! (> (len location-id) u0) err-invalid-location)
    
    ;; Store farm data
    (map-set farms farm-id {
      owner: tx-sender,
      location-id: location-id,
      latitude: latitude,
      longitude: longitude,
      farm-name: farm-name,
      registered-at: stacks-block-height,
      active: true
    })
    
    ;; Update farmer's farm list
    (map-set farmer-farms { farmer: tx-sender, index: farmer-count } farm-id)
    (map-set farmer-farm-count tx-sender (+ farmer-count u1))
    
    ;; Update location's farm list
    (map-set location-farms { location-id: location-id, index: location-count } farm-id)
    (map-set location-farm-count location-id (+ location-count u1))
    
    ;; Increment nonce
    (var-set farm-nonce farm-id)
    
    (ok farm-id)
  )
)

;; Record sowing event and calculate emergence window
(define-public (record-sowing
    (farm-id uint)
    (season (string-ascii 20))
    (sowing-date uint)
    (custom-window-days (optional uint))
  )
  (let
    (
      (farm-data (unwrap! (get-farm farm-id) err-farm-not-found))
      (window-days (default-to (var-get default-emergence-duration) custom-window-days))
      (window-blocks (days-to-blocks window-days))
      (emergence-start (+ sowing-date (days-to-blocks min-emergence-days)))
      (emergence-end (+ sowing-date window-blocks))
    )
    ;; Verify caller is farm owner
    (asserts! (is-eq tx-sender (get owner farm-data)) err-unauthorized)
    
    ;; Verify farm is active
    (asserts! (get active farm-data) err-unauthorized)
    
    ;; Verify window duration is valid
    (asserts! (and (>= window-days min-emergence-days) (<= window-days max-emergence-days)) 
              err-invalid-window-duration)
    
    ;; Verify sowing date is not in the future
    (asserts! (<= sowing-date stacks-block-height) err-invalid-date)
    
    ;; Check if sowing already recorded for this season (update if exists)
    (map-set sowing-events
      { farm-id: farm-id, season: season }
      {
        sowing-date: sowing-date,
        emergence-start: emergence-start,
        emergence-end: emergence-end,
        window-duration: window-days,
        recorded-by: tx-sender,
        recorded-at: stacks-block-height,
        status: (if (>= stacks-block-height emergence-start)
                    (if (<= stacks-block-height emergence-end) "active" "completed")
                    "pending")
      }
    )
    
    ;; Update active window status
    (if (and (>= stacks-block-height emergence-start) (<= stacks-block-height emergence-end))
      (map-set active-windows farm-id true)
      (map-set active-windows farm-id false)
    )
    
    (ok {
      emergence-start: emergence-start,
      emergence-end: emergence-end,
      window-days: window-days
    })
  )
)

;; Update sowing event status
(define-public (update-sowing-status
    (farm-id uint)
    (season (string-ascii 20))
    (new-status (string-ascii 20))
  )
  (let
    (
      (farm-data (unwrap! (get-farm farm-id) err-farm-not-found))
      (sowing-data (unwrap! (get-sowing-event farm-id season) err-farm-not-found))
    )
    ;; Verify caller is farm owner
    (asserts! (is-eq tx-sender (get owner farm-data)) err-unauthorized)
    
    ;; Update status
    (map-set sowing-events
      { farm-id: farm-id, season: season }
      (merge sowing-data { status: new-status })
    )
    
    (ok true)
  )
)

;; Deactivate a farm
(define-public (deactivate-farm (farm-id uint))
  (let
    (
      (farm-data (unwrap! (get-farm farm-id) err-farm-not-found))
    )
    ;; Verify caller is farm owner
    (asserts! (is-eq tx-sender (get owner farm-data)) err-unauthorized)
    
    ;; Update farm status
    (map-set farms farm-id (merge farm-data { active: false }))
    
    ;; Remove from active windows
    (map-delete active-windows farm-id)
    
    (ok true)
  )
)

;; Reactivate a farm
(define-public (reactivate-farm (farm-id uint))
  (let
    (
      (farm-data (unwrap! (get-farm farm-id) err-farm-not-found))
    )
    ;; Verify caller is farm owner
    (asserts! (is-eq tx-sender (get owner farm-data)) err-unauthorized)
    
    ;; Update farm status
    (map-set farms farm-id (merge farm-data { active: true }))
    
    (ok true)
  )
)

;; title: sowing-window-overlay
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

