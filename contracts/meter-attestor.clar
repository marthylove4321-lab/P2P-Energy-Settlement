;; title: meter-attestor
;; version: 1.0.0
;; summary: Meter Reading Verification Contract
;; description: Accepts signed kWh readings from approved meters

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-authorized (err u101))
(define-constant err-meter-not-registered (err u102))
(define-constant err-meter-already-registered (err u103))
(define-constant err-invalid-signature (err u104))
(define-constant err-invalid-reading (err u105))
(define-constant err-stale-reading (err u106))
(define-constant err-duplicate-reading (err u107))
(define-constant err-invalid-timestamp (err u108))
(define-constant err-meter-deactivated (err u109))

(define-constant max-reading-age u1440) ;; ~10 days in blocks (assuming 10 min blocks)
(define-constant min-kwh u0)
(define-constant max-kwh u1000000) ;; 1 million kWh max reading

;; Data Variables
(define-data-var total-meters uint u0)
(define-data-var total-readings uint u0)
(define-data-var total-energy-recorded uint u0)
(define-data-var contract-paused bool false)

;; Data Maps
(define-map meters
  { meter-id: (string-ascii 64) }
  {
    owner: principal,
    pubkey: (buff 33),
    registered-at: uint,
    active: bool,
    meter-type: (string-ascii 20),
    location-hash: (buff 32)
  }
)

(define-map meter-readings
  { meter-id: (string-ascii 64), reading-id: uint }
  {
    kwh-amount: uint,
    timestamp: uint,
    block-height: uint,
    signature: (buff 65),
    reading-type: (string-ascii 12),
    validated: bool
  }
)

(define-map meter-reading-counter
  { meter-id: (string-ascii 64) }
  { count: uint }
)

(define-map meter-energy-totals
  { meter-id: (string-ascii 64) }
  {
    total-production: uint,
    total-consumption: uint,
    last-reading-block: uint
  }
)

(define-map reading-nonces
  { meter-id: (string-ascii 64), nonce: uint }
  { used: bool }
)

;; Private Functions
(define-private (is-meter-registered (meter-id (string-ascii 64)))
  (is-some (map-get? meters { meter-id: meter-id }))
)

(define-private (is-meter-active (meter-id (string-ascii 64)))
  (match (map-get? meters { meter-id: meter-id })
    meter (get active meter)
    false
  )
)

(define-private (is-reading-fresh (timestamp uint))
  (and
    (<= timestamp stacks-block-height)
    (> timestamp (- stacks-block-height max-reading-age))
  )
)

(define-private (is-nonce-used (meter-id (string-ascii 64)) (nonce uint))
  (default-to false (get used (map-get? reading-nonces { meter-id: meter-id, nonce: nonce })))
)

(define-private (increment-reading-counter (meter-id (string-ascii 64)))
  (let
    (
      (current (default-to { count: u0 } (map-get? meter-reading-counter { meter-id: meter-id })))
    )
    (map-set meter-reading-counter
      { meter-id: meter-id }
      { count: (+ (get count current) u1) }
    )
    (get count current)
  )
)

(define-private (update-energy-totals
  (meter-id (string-ascii 64))
  (kwh uint)
  (reading-type (string-ascii 12))
)
  (let
    (
      (current (default-to
        { total-production: u0, total-consumption: u0, last-reading-block: u0 }
        (map-get? meter-energy-totals { meter-id: meter-id })
      ))
    )
    (if (is-eq reading-type "production")
      (map-set meter-energy-totals
        { meter-id: meter-id }
        {
          total-production: (+ (get total-production current) kwh),
          total-consumption: (get total-consumption current),
          last-reading-block: stacks-block-height
        }
      )
      (map-set meter-energy-totals
        { meter-id: meter-id }
        {
          total-production: (get total-production current),
          total-consumption: (+ (get total-consumption current) kwh),
          last-reading-block: stacks-block-height
        }
      )
    )
    true
  )
)

;; Public Functions
(define-public (register-meter
  (meter-id (string-ascii 64))
  (pubkey (buff 33))
  (meter-type (string-ascii 20))
  (location-hash (buff 32))
)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (not (is-meter-registered meter-id)) err-meter-already-registered)
    
    (map-set meters
      { meter-id: meter-id }
      {
        owner: tx-sender,
        pubkey: pubkey,
        registered-at: stacks-block-height,
        active: true,
        meter-type: meter-type,
        location-hash: location-hash
      }
    )
    
    (var-set total-meters (+ (var-get total-meters) u1))
    (ok true)
  )
)

(define-public (deactivate-meter (meter-id (string-ascii 64)))
  (let
    (
      (meter (unwrap! (map-get? meters { meter-id: meter-id }) err-meter-not-registered))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (get active meter) err-meter-deactivated)
    
    (map-set meters
      { meter-id: meter-id }
      (merge meter { active: false })
    )
    (ok true)
  )
)

(define-public (reactivate-meter (meter-id (string-ascii 64)))
  (let
    (
      (meter (unwrap! (map-get? meters { meter-id: meter-id }) err-meter-not-registered))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (not (get active meter)) err-meter-deactivated)
    
    (map-set meters
      { meter-id: meter-id }
      (merge meter { active: true })
    )
    (ok true)
  )
)

(define-public (submit-reading
  (meter-id (string-ascii 64))
  (kwh-amount uint)
  (timestamp uint)
  (nonce uint)
  (signature (buff 65))
  (reading-type (string-ascii 12))
)
  (let
    (
      (meter (unwrap! (map-get? meters { meter-id: meter-id }) err-meter-not-registered))
      (reading-id (increment-reading-counter meter-id))
    )
    ;; Validations
    (asserts! (not (var-get contract-paused)) err-owner-only)
    (asserts! (get active meter) err-meter-deactivated)
    (asserts! (>= kwh-amount min-kwh) err-invalid-reading)
    (asserts! (<= kwh-amount max-kwh) err-invalid-reading)
    (asserts! (is-reading-fresh timestamp) err-stale-reading)
    (asserts! (not (is-nonce-used meter-id nonce)) err-duplicate-reading)
    (asserts! (or (is-eq reading-type "production") (is-eq reading-type "consumption")) err-invalid-reading)
    
    ;; Note: In production, verify signature against meter pubkey
    ;; For simplicity, we accept the signature as valid in this implementation
    
    ;; Mark nonce as used
    (map-set reading-nonces
      { meter-id: meter-id, nonce: nonce }
      { used: true }
    )
    
    ;; Store reading
    (map-set meter-readings
      { meter-id: meter-id, reading-id: reading-id }
      {
        kwh-amount: kwh-amount,
        timestamp: timestamp,
        block-height: stacks-block-height,
        signature: signature,
        reading-type: reading-type,
        validated: true
      }
    )
    
    ;; Update totals
    (update-energy-totals meter-id kwh-amount reading-type)
    (var-set total-readings (+ (var-get total-readings) u1))
    (var-set total-energy-recorded (+ (var-get total-energy-recorded) kwh-amount))
    
    (ok reading-id)
  )
)

(define-public (toggle-contract-pause)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set contract-paused (not (var-get contract-paused)))
    (ok (var-get contract-paused))
  )
)

;; Read-Only Functions
(define-read-only (get-meter (meter-id (string-ascii 64)))
  (map-get? meters { meter-id: meter-id })
)

(define-read-only (get-reading (meter-id (string-ascii 64)) (reading-id uint))
  (map-get? meter-readings { meter-id: meter-id, reading-id: reading-id })
)

(define-read-only (get-meter-reading-count (meter-id (string-ascii 64)))
  (default-to { count: u0 } (map-get? meter-reading-counter { meter-id: meter-id }))
)

(define-read-only (get-meter-energy-totals (meter-id (string-ascii 64)))
  (map-get? meter-energy-totals { meter-id: meter-id })
)

(define-read-only (is-meter-authorized (meter-id (string-ascii 64)))
  (and (is-meter-registered meter-id) (is-meter-active meter-id))
)

(define-read-only (get-total-meters)
  (var-get total-meters)
)

(define-read-only (get-total-readings)
  (var-get total-readings)
)

(define-read-only (get-total-energy-recorded)
  (var-get total-energy-recorded)
)

(define-read-only (get-contract-status)
  {
    paused: (var-get contract-paused),
    total-meters: (var-get total-meters),
    total-readings: (var-get total-readings),
    total-energy: (var-get total-energy-recorded)
  }
)

