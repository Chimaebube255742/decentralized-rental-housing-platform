;; Lease Management and Payments Smart Contract
;; Manages digital lease agreements, security deposits, rent payments, and maintenance requests

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-amount (err u104))
(define-constant err-lease-expired (err u105))
(define-constant err-payment-too-early (err u106))
(define-constant err-insufficient-balance (err u107))
(define-constant err-lease-active (err u108))
(define-constant err-invalid-status (err u109))
(define-constant err-deposit-locked (err u110))

;; Grace period for late payments (in blocks, ~7 days)
(define-constant grace-period u1008)

;; Late fee percentage (5%)
(define-constant late-fee-rate u5)

;; Data Variables
(define-data-var lease-nonce uint u0)
(define-data-var maintenance-nonce uint u0)

;; Data Maps
(define-map leases
  { lease-id: uint }
  {
    landlord: principal,
    tenant: principal,
    property-id: (string-ascii 64),
    monthly-rent: uint,
    security-deposit: uint,
    start-block: uint,
    end-block: uint,
    payment-day: uint,
    last-payment-block: uint,
    status: (string-ascii 20),
    deposit-released: bool,
    subletting-allowed: bool
  }
)

(define-map deposit-escrow
  { lease-id: uint }
  {
    amount: uint,
    locked: bool,
    dispute-active: bool
  }
)

(define-map rent-payments
  { lease-id: uint, payment-id: uint }
  {
    amount: uint,
    paid-at-block: uint,
    late-fee: uint,
    paid-by: principal
  }
)

(define-map maintenance-requests
  { request-id: uint }
  {
    lease-id: uint,
    tenant: principal,
    landlord: principal,
    description: (string-utf8 256),
    submitted-at: uint,
    resolved-at: (optional uint),
    status: (string-ascii 20),
    urgency: (string-ascii 20)
  }
)

(define-map subletting-requests
  { lease-id: uint }
  {
    subtenant: principal,
    requested-at: uint,
    approved: bool,
    rejected: bool
  }
)

;; Payment tracking per lease
(define-map payment-counter
  { lease-id: uint }
  { count: uint }
)

;; Read-only functions
(define-read-only (get-lease (lease-id uint))
  (map-get? leases { lease-id: lease-id })
)

(define-read-only (get-deposit-escrow (lease-id uint))
  (map-get? deposit-escrow { lease-id: lease-id })
)

(define-read-only (get-maintenance-request (request-id uint))
  (map-get? maintenance-requests { request-id: request-id })
)

(define-read-only (get-payment (lease-id uint) (payment-id uint))
  (map-get? rent-payments { lease-id: lease-id, payment-id: payment-id })
)

(define-read-only (get-subletting-request (lease-id uint))
  (map-get? subletting-requests { lease-id: lease-id })
)

(define-read-only (calculate-late-fee (rent-amount uint))
  (/ (* rent-amount late-fee-rate) u100)
)

(define-read-only (is-payment-late (lease-id uint))
  (match (map-get? leases { lease-id: lease-id })
    lease-data
      (let
        (
          (blocks-since-payment (- stacks-block-height (get last-payment-block lease-data)))
          (blocks-per-month u4320)
        )
        (> blocks-since-payment (+ blocks-per-month grace-period))
      )
    false
  )
)

;; Public functions
(define-public (create-lease
  (tenant principal)
  (property-id (string-ascii 64))
  (monthly-rent uint)
  (security-deposit uint)
  (lease-duration-blocks uint)
  (payment-day uint)
  (subletting-allowed bool)
)
  (let
    (
      (lease-id (var-get lease-nonce))
      (landlord tx-sender)
    )
    (asserts! (> monthly-rent u0) err-invalid-amount)
    (asserts! (> security-deposit u0) err-invalid-amount)
    (asserts! (> lease-duration-blocks u0) err-invalid-amount)
    
    ;; Store lease data
    (map-set leases
      { lease-id: lease-id }
      {
        landlord: landlord,
        tenant: tenant,
        property-id: property-id,
        monthly-rent: monthly-rent,
        security-deposit: security-deposit,
        start-block: stacks-block-height,
        end-block: (+ stacks-block-height lease-duration-blocks),
        payment-day: payment-day,
        last-payment-block: stacks-block-height,
        status: "active",
        deposit-released: false,
        subletting-allowed: subletting-allowed
      }
    )
    
    ;; Initialize deposit escrow
    (map-set deposit-escrow
      { lease-id: lease-id }
      {
        amount: u0,
        locked: false,
        dispute-active: false
      }
    )
    
    ;; Initialize payment counter
    (map-set payment-counter
      { lease-id: lease-id }
      { count: u0 }
    )
    
    (var-set lease-nonce (+ lease-id u1))
    (ok lease-id)
  )
)

(define-public (deposit-security-deposit (lease-id uint))
  (let
    (
      (lease-data (unwrap! (map-get? leases { lease-id: lease-id }) err-not-found))
      (escrow-data (unwrap! (map-get? deposit-escrow { lease-id: lease-id }) err-not-found))
      (deposit-amount (get security-deposit lease-data))
    )
    (asserts! (is-eq tx-sender (get tenant lease-data)) err-unauthorized)
    (asserts! (is-eq (get amount escrow-data) u0) err-already-exists)
    
    ;; Transfer deposit to contract
    (try! (stx-transfer? deposit-amount tx-sender (as-contract tx-sender)))
    
    ;; Update escrow
    (map-set deposit-escrow
      { lease-id: lease-id }
      (merge escrow-data { amount: deposit-amount, locked: true })
    )
    
    (ok true)
  )
)

(define-public (pay-rent (lease-id uint))
  (let
    (
      (lease-data (unwrap! (map-get? leases { lease-id: lease-id }) err-not-found))
      (payment-count-data (unwrap! (map-get? payment-counter { lease-id: lease-id }) err-not-found))
      (payment-id (get count payment-count-data))
      (rent-amount (get monthly-rent lease-data))
      (is-late (is-payment-late lease-id))
      (late-fee (if is-late (calculate-late-fee rent-amount) u0))
      (total-payment (+ rent-amount late-fee))
    )
    (asserts! (is-eq tx-sender (get tenant lease-data)) err-unauthorized)
    (asserts! (is-eq (get status lease-data) "active") err-invalid-status)
    (asserts! (< stacks-block-height (get end-block lease-data)) err-lease-expired)
    
    ;; Transfer rent to landlord
    (try! (stx-transfer? total-payment tx-sender (get landlord lease-data)))
    
    ;; Record payment
    (map-set rent-payments
      { lease-id: lease-id, payment-id: payment-id }
      {
        amount: rent-amount,
        paid-at-block: stacks-block-height,
        late-fee: late-fee,
        paid-by: tx-sender
      }
    )
    
    ;; Update lease payment tracking
    (map-set leases
      { lease-id: lease-id }
      (merge lease-data { last-payment-block: stacks-block-height })
    )
    
    ;; Increment payment counter
    (map-set payment-counter
      { lease-id: lease-id }
      { count: (+ payment-id u1) }
    )
    
    (ok payment-id)
  )
)

(define-public (submit-maintenance-request
  (lease-id uint)
  (description (string-utf8 256))
  (urgency (string-ascii 20))
)
  (let
    (
      (lease-data (unwrap! (map-get? leases { lease-id: lease-id }) err-not-found))
      (request-id (var-get maintenance-nonce))
    )
    (asserts! (is-eq tx-sender (get tenant lease-data)) err-unauthorized)
    (asserts! (is-eq (get status lease-data) "active") err-invalid-status)
    
    (map-set maintenance-requests
      { request-id: request-id }
      {
        lease-id: lease-id,
        tenant: (get tenant lease-data),
        landlord: (get landlord lease-data),
        description: description,
        submitted-at: stacks-block-height,
        resolved-at: none,
        status: "pending",
        urgency: urgency
      }
    )
    
    (var-set maintenance-nonce (+ request-id u1))
    (ok request-id)
  )
)

(define-public (resolve-maintenance-request (request-id uint))
  (let
    (
      (request-data (unwrap! (map-get? maintenance-requests { request-id: request-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get landlord request-data)) err-unauthorized)
    (asserts! (is-eq (get status request-data) "pending") err-invalid-status)
    
    (map-set maintenance-requests
      { request-id: request-id }
      (merge request-data {
        resolved-at: (some stacks-block-height),
        status: "resolved"
      })
    )
    
    (ok true)
  )
)

(define-public (request-subletting (lease-id uint) (subtenant principal))
  (let
    (
      (lease-data (unwrap! (map-get? leases { lease-id: lease-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get tenant lease-data)) err-unauthorized)
    (asserts! (get subletting-allowed lease-data) err-unauthorized)
    (asserts! (is-eq (get status lease-data) "active") err-invalid-status)
    
    (map-set subletting-requests
      { lease-id: lease-id }
      {
        subtenant: subtenant,
        requested-at: stacks-block-height,
        approved: false,
        rejected: false
      }
    )
    
    (ok true)
  )
)

(define-public (approve-subletting (lease-id uint))
  (let
    (
      (lease-data (unwrap! (map-get? leases { lease-id: lease-id }) err-not-found))
      (sublet-request (unwrap! (map-get? subletting-requests { lease-id: lease-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get landlord lease-data)) err-unauthorized)
    
    (map-set subletting-requests
      { lease-id: lease-id }
      (merge sublet-request { approved: true })
    )
    
    (ok true)
  )
)

(define-public (reject-subletting (lease-id uint))
  (let
    (
      (lease-data (unwrap! (map-get? leases { lease-id: lease-id }) err-not-found))
      (sublet-request (unwrap! (map-get? subletting-requests { lease-id: lease-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get landlord lease-data)) err-unauthorized)
    
    (map-set subletting-requests
      { lease-id: lease-id }
      (merge sublet-request { rejected: true })
    )
    
    (ok true)
  )
)

(define-public (release-deposit (lease-id uint) (amount-to-release uint))
  (let
    (
      (lease-data (unwrap! (map-get? leases { lease-id: lease-id }) err-not-found))
      (escrow-data (unwrap! (map-get? deposit-escrow { lease-id: lease-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get landlord lease-data)) err-unauthorized)
    (asserts! (>= stacks-block-height (get end-block lease-data)) err-lease-active)
    (asserts! (not (get dispute-active escrow-data)) err-deposit-locked)
    (asserts! (<= amount-to-release (get amount escrow-data)) err-invalid-amount)
    
    ;; Transfer deposit back to tenant
    (try! (as-contract (stx-transfer? amount-to-release tx-sender (get tenant lease-data))))
    
    ;; Update escrow
    (map-set deposit-escrow
      { lease-id: lease-id }
      (merge escrow-data {
        amount: (- (get amount escrow-data) amount-to-release),
        locked: (> (- (get amount escrow-data) amount-to-release) u0)
      })
    )
    
    ;; Mark deposit as released if fully released
    (if (is-eq amount-to-release (get amount escrow-data))
      (map-set leases
        { lease-id: lease-id }
        (merge lease-data { deposit-released: true, status: "completed" })
      )
      true
    )
    
    (ok true)
  )
)

(define-public (terminate-lease (lease-id uint))
  (let
    (
      (lease-data (unwrap! (map-get? leases { lease-id: lease-id }) err-not-found))
    )
    (asserts! (or
      (is-eq tx-sender (get landlord lease-data))
      (is-eq tx-sender (get tenant lease-data))
    ) err-unauthorized)
    
    (map-set leases
      { lease-id: lease-id }
      (merge lease-data { status: "terminated" })
    )
    
    (ok true)
  )
)


;; title: lease-management-and-payments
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

