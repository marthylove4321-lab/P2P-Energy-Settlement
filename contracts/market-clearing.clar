;; title: market-clearing
;; version: 1.0.0
;; summary: Energy Market Settlement Contract
;; description: Matches bids/asks and settles transfers and fees

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-invalid-order (err u201))
(define-constant err-order-not-found (err u202))
(define-constant err-insufficient-balance (err u203))
(define-constant err-order-expired (err u204))
(define-constant err-order-filled (err u205))
(define-constant err-invalid-price (err u206))
(define-constant err-invalid-amount (err u207))
(define-constant err-no-match (err u208))
(define-constant err-transfer-failed (err u209))

(define-constant min-order-kwh u1)
(define-constant max-order-kwh u100000)
(define-constant min-price-limit u1000) ;; 0.001 STX per kWh (in microSTX)
(define-constant max-price-limit u10000000) ;; 10 STX per kWh
(define-constant order-expiry-blocks u144) ;; ~1 day
(define-constant platform-fee-basis-points u250) ;; 2.5%
(define-constant grid-fee-basis-points u250) ;; 2.5%

;; Data Variables
(define-data-var order-counter uint u0)
(define-data-var trade-counter uint u0)
(define-data-var total-volume-traded uint u0)
(define-data-var total-fees-collected uint u0)
(define-data-var market-paused bool false)

;; Data Maps
(define-map orders
  { order-id: uint }
  {
    trader: principal,
    order-type: (string-ascii 4),
    kwh-amount: uint,
    kwh-filled: uint,
    price-per-kwh: uint,
    created-at: uint,
    expires-at: uint,
    active: bool,
    cancelled: bool
  }
)

(define-map trades
  { trade-id: uint }
  {
    bid-order-id: uint,
    ask-order-id: uint,
    buyer: principal,
    seller: principal,
    kwh-amount: uint,
    price-per-kwh: uint,
    total-price: uint,
    platform-fee: uint,
    grid-fee: uint,
    executed-at: uint
  }
)

(define-map user-orders
  { trader: principal }
  { order-ids: (list 100 uint) }
)

(define-map energy-balances
  { user: principal }
  { balance: uint }
)

;; Private Functions
(define-private (is-order-valid (order-id uint))
  (match (map-get? orders { order-id: order-id })
    order (and
      (get active order)
      (not (get cancelled order))
      (<= stacks-block-height (get expires-at order))
      (< (get kwh-filled order) (get kwh-amount order))
    )
    false
  )
)

(define-private (calculate-fees (amount uint))
  {
    platform-fee: (/ (* amount platform-fee-basis-points) u10000),
    grid-fee: (/ (* amount grid-fee-basis-points) u10000)
  }
)

(define-private (add-order-to-user (trader principal) (order-id uint))
  (let
    (
      (current-orders (default-to { order-ids: (list) } (map-get? user-orders { trader: trader })))
      (updated-list (unwrap-panic (as-max-len? (append (get order-ids current-orders) order-id) u100)))
    )
    (map-set user-orders { trader: trader } { order-ids: updated-list })
    true
  )
)

(define-private (update-energy-balance (user principal) (amount uint) (add bool))
  (let
    (
      (current (default-to { balance: u0 } (map-get? energy-balances { user: user })))
      (new-balance (if add
        (+ (get balance current) amount)
        (- (get balance current) amount)
      ))
    )
    (map-set energy-balances { user: user } { balance: new-balance })
    true
  )
)

;; Public Functions
(define-public (place-bid
  (kwh-amount uint)
  (max-price-per-kwh uint)
)
  (let
    (
      (order-id (+ (var-get order-counter) u1))
    )
    ;; Validations
    (asserts! (not (var-get market-paused)) err-owner-only)
    (asserts! (>= kwh-amount min-order-kwh) err-invalid-amount)
    (asserts! (<= kwh-amount max-order-kwh) err-invalid-amount)
    (asserts! (>= max-price-per-kwh min-price-limit) err-invalid-price)
    (asserts! (<= max-price-per-kwh max-price-limit) err-invalid-price)
    
    ;; Create order
    (map-set orders
      { order-id: order-id }
      {
        trader: tx-sender,
        order-type: "bid",
        kwh-amount: kwh-amount,
        kwh-filled: u0,
        price-per-kwh: max-price-per-kwh,
        created-at: stacks-block-height,
        expires-at: (+ stacks-block-height order-expiry-blocks),
        active: true,
        cancelled: false
      }
    )
    
    (var-set order-counter order-id)
    (add-order-to-user tx-sender order-id)
    (ok order-id)
  )
)

(define-public (place-ask
  (kwh-amount uint)
  (min-price-per-kwh uint)
)
  (let
    (
      (order-id (+ (var-get order-counter) u1))
    )
    ;; Validations
    (asserts! (not (var-get market-paused)) err-owner-only)
    (asserts! (>= kwh-amount min-order-kwh) err-invalid-amount)
    (asserts! (<= kwh-amount max-order-kwh) err-invalid-amount)
    (asserts! (>= min-price-per-kwh min-price-limit) err-invalid-price)
    (asserts! (<= min-price-per-kwh max-price-limit) err-invalid-price)
    
    ;; Create order
    (map-set orders
      { order-id: order-id }
      {
        trader: tx-sender,
        order-type: "ask",
        kwh-amount: kwh-amount,
        kwh-filled: u0,
        price-per-kwh: min-price-per-kwh,
        created-at: stacks-block-height,
        expires-at: (+ stacks-block-height order-expiry-blocks),
        active: true,
        cancelled: false
      }
    )
    
    (var-set order-counter order-id)
    (add-order-to-user tx-sender order-id)
    (ok order-id)
  )
)

(define-public (cancel-order (order-id uint))
  (let
    (
      (order (unwrap! (map-get? orders { order-id: order-id }) err-order-not-found))
    )
    (asserts! (is-eq tx-sender (get trader order)) err-owner-only)
    (asserts! (get active order) err-order-filled)
    (asserts! (not (get cancelled order)) err-order-filled)
    
    (map-set orders
      { order-id: order-id }
      (merge order { cancelled: true, active: false })
    )
    (ok true)
  )
)

(define-public (execute-trade
  (bid-order-id uint)
  (ask-order-id uint)
  (kwh-amount uint)
)
  (let
    (
      (bid-order (unwrap! (map-get? orders { order-id: bid-order-id }) err-order-not-found))
      (ask-order (unwrap! (map-get? orders { order-id: ask-order-id }) err-order-not-found))
      (buyer (get trader bid-order))
      (seller (get trader ask-order))
      (clearing-price (get price-per-kwh ask-order))
      (total-price (* kwh-amount clearing-price))
      (fees (calculate-fees total-price))
      (total-fees (+ (get platform-fee fees) (get grid-fee fees)))
      (seller-payment (- total-price total-fees))
      (trade-id (+ (var-get trade-counter) u1))
    )
    ;; Validations
    (asserts! (not (var-get market-paused)) err-owner-only)
    (asserts! (is-eq (get order-type bid-order) "bid") err-invalid-order)
    (asserts! (is-eq (get order-type ask-order) "ask") err-invalid-order)
    (asserts! (is-order-valid bid-order-id) err-order-expired)
    (asserts! (is-order-valid ask-order-id) err-order-expired)
    (asserts! (>= (get price-per-kwh bid-order) (get price-per-kwh ask-order)) err-no-match)
    (asserts! (<= kwh-amount (- (get kwh-amount bid-order) (get kwh-filled bid-order))) err-invalid-amount)
    (asserts! (<= kwh-amount (- (get kwh-amount ask-order) (get kwh-filled ask-order))) err-invalid-amount)
    
    ;; Transfer payment from buyer to seller
    (try! (stx-transfer? seller-payment buyer seller))
    (try! (stx-transfer? (get platform-fee fees) buyer (as-contract tx-sender)))
    (try! (stx-transfer? (get grid-fee fees) buyer (as-contract tx-sender)))
    
    ;; Update order fills
    (map-set orders
      { order-id: bid-order-id }
      (merge bid-order {
        kwh-filled: (+ (get kwh-filled bid-order) kwh-amount),
        active: (< (+ (get kwh-filled bid-order) kwh-amount) (get kwh-amount bid-order))
      })
    )
    
    (map-set orders
      { order-id: ask-order-id }
      (merge ask-order {
        kwh-filled: (+ (get kwh-filled ask-order) kwh-amount),
        active: (< (+ (get kwh-filled ask-order) kwh-amount) (get kwh-amount ask-order))
      })
    )
    
    ;; Record trade
    (map-set trades
      { trade-id: trade-id }
      {
        bid-order-id: bid-order-id,
        ask-order-id: ask-order-id,
        buyer: buyer,
        seller: seller,
        kwh-amount: kwh-amount,
        price-per-kwh: clearing-price,
        total-price: total-price,
        platform-fee: (get platform-fee fees),
        grid-fee: (get grid-fee fees),
        executed-at: stacks-block-height
      }
    )
    
    ;; Update energy balances
    (update-energy-balance buyer kwh-amount true)
    (update-energy-balance seller kwh-amount false)
    
    ;; Update statistics
    (var-set trade-counter trade-id)
    (var-set total-volume-traded (+ (var-get total-volume-traded) kwh-amount))
    (var-set total-fees-collected (+ (var-get total-fees-collected) total-fees))
    
    (ok trade-id)
  )
)

(define-public (toggle-market-pause)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set market-paused (not (var-get market-paused)))
    (ok (var-get market-paused))
  )
)

;; Read-Only Functions
(define-read-only (get-order (order-id uint))
  (map-get? orders { order-id: order-id })
)

(define-read-only (get-trade (trade-id uint))
  (map-get? trades { trade-id: trade-id })
)

(define-read-only (get-user-orders (trader principal))
  (default-to { order-ids: (list) } (map-get? user-orders { trader: trader }))
)

(define-read-only (get-energy-balance (user principal))
  (default-to { balance: u0 } (map-get? energy-balances { user: user }))
)

(define-read-only (get-order-counter)
  (var-get order-counter)
)

(define-read-only (get-trade-counter)
  (var-get trade-counter)
)

(define-read-only (get-total-volume-traded)
  (var-get total-volume-traded)
)

(define-read-only (get-total-fees-collected)
  (var-get total-fees-collected)
)

(define-read-only (get-market-status)
  {
    paused: (var-get market-paused),
    total-orders: (var-get order-counter),
    total-trades: (var-get trade-counter),
    volume-traded: (var-get total-volume-traded),
    fees-collected: (var-get total-fees-collected)
  }
)

