;; Tenant Screening and Reputation Smart Contract
;; Manages tenant and landlord reputation, verification, and dispute resolution

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-unauthorized (err u202))
(define-constant err-already-exists (err u203))
(define-constant err-invalid-score (err u204))
(define-constant err-dispute-not-active (err u205))
(define-constant err-already-verified (err u206))
(define-constant err-invalid-evidence (err u207))
(define-constant err-dispute-resolved (err u208))

;; Reputation score bounds
(define-constant min-score u0)
(define-constant max-score u1000)
(define-constant default-score u500)

;; Incentive amounts
(define-constant good-tenant-discount u10) ;; 10% discount on deposits
(define-constant renewal-bonus u50) ;; Bonus points for renewal

;; Data Variables
(define-data-var dispute-nonce uint u0)
(define-data-var verification-nonce uint u0)

;; Data Maps
(define-map tenant-profiles
  { tenant: principal }
  {
    reputation-score: uint,
    total-leases: uint,
    on-time-payments: uint,
    late-payments: uint,
    total-payments: uint,
    verified: bool,
    verification-timestamp: (optional uint),
    active-leases: uint
  }
)

(define-map landlord-profiles
  { landlord: principal }
  {
    reputation-score: uint,
    total-properties: uint,
    maintenance-response-time: uint,
    fair-treatment-score: uint,
    total-disputes: uint,
    disputes-won: uint,
    verified: bool,
    verification-timestamp: (optional uint)
  }
)

(define-map rental-history
  { tenant: principal, history-id: uint }
  {
    landlord: principal,
    property-id: (string-ascii 64),
    start-block: uint,
    end-block: uint,
    final-rating: uint,
    deposit-returned: bool,
    notes: (string-utf8 256)
  }
)

(define-map tenant-history-counter
  { tenant: principal }
  { count: uint }
)

(define-map verification-records
  { verification-id: uint }
  {
    subject: principal,
    verification-type: (string-ascii 32),
    verified-by: principal,
    timestamp: uint,
    score-impact: uint,
    is-tenant: bool
  }
)

(define-map disputes
  { dispute-id: uint }
  {
    tenant: principal,
    landlord: principal,
    lease-id: uint,
    filed-by: principal,
    reason: (string-utf8 256),
    evidence-hash: (string-ascii 64),
    filed-at: uint,
    resolved-at: (optional uint),
    resolution: (string-utf8 256),
    winner: (optional principal),
    arbitrator: (optional principal),
    status: (string-ascii 20)
  }
)

(define-map deposit-disputes
  { dispute-id: uint }
  {
    amount-disputed: uint,
    tenant-evidence: (string-ascii 64),
    landlord-evidence: (string-ascii 64),
    photos-count: uint
  }
)

(define-map incentive-records
  { tenant: principal }
  {
    total-incentives: uint,
    deposit-discounts: uint,
    renewal-bonuses: uint,
    last-incentive-block: uint
  }
)

;; Read-only functions
(define-read-only (get-tenant-profile (tenant principal))
  (default-to
    {
      reputation-score: default-score,
      total-leases: u0,
      on-time-payments: u0,
      late-payments: u0,
      total-payments: u0,
      verified: false,
      verification-timestamp: none,
      active-leases: u0
    }
    (map-get? tenant-profiles { tenant: tenant })
  )
)

(define-read-only (get-landlord-profile (landlord principal))
  (default-to
    {
      reputation-score: default-score,
      total-properties: u0,
      maintenance-response-time: u0,
      fair-treatment-score: default-score,
      total-disputes: u0,
      disputes-won: u0,
      verified: false,
      verification-timestamp: none
    }
    (map-get? landlord-profiles { landlord: landlord })
  )
)

(define-read-only (get-rental-history (tenant principal) (history-id uint))
  (map-get? rental-history { tenant: tenant, history-id: history-id })
)

(define-read-only (get-dispute (dispute-id uint))
  (map-get? disputes { dispute-id: dispute-id })
)

(define-read-only (get-deposit-dispute-details (dispute-id uint))
  (map-get? deposit-disputes { dispute-id: dispute-id })
)

(define-read-only (get-incentive-record (tenant principal))
  (map-get? incentive-records { tenant: tenant })
)

(define-read-only (calculate-deposit-discount (base-deposit uint) (tenant principal))
  (let
    (
      (profile (get-tenant-profile tenant))
      (score (get reputation-score profile))
    )
    (if (>= score u800)
      (/ (* base-deposit good-tenant-discount) u100)
      u0
    )
  )
)

(define-read-only (get-verification (verification-id uint))
  (map-get? verification-records { verification-id: verification-id })
)

;; Public functions
(define-public (initialize-tenant-profile)
  (let
    (
      (tenant tx-sender)
    )
    (asserts! (is-none (map-get? tenant-profiles { tenant: tenant })) err-already-exists)
    
    (map-set tenant-profiles
      { tenant: tenant }
      {
        reputation-score: default-score,
        total-leases: u0,
        on-time-payments: u0,
        late-payments: u0,
        total-payments: u0,
        verified: false,
        verification-timestamp: none,
        active-leases: u0
      }
    )
    
    (map-set tenant-history-counter
      { tenant: tenant }
      { count: u0 }
    )
    
    (ok true)
  )
)

(define-public (initialize-landlord-profile)
  (let
    (
      (landlord tx-sender)
    )
    (asserts! (is-none (map-get? landlord-profiles { landlord: landlord })) err-already-exists)
    
    (map-set landlord-profiles
      { landlord: landlord }
      {
        reputation-score: default-score,
        total-properties: u0,
        maintenance-response-time: u0,
        fair-treatment-score: default-score,
        total-disputes: u0,
        disputes-won: u0,
        verified: false,
        verification-timestamp: none
      }
    )
    
    (ok true)
  )
)

(define-public (record-payment (tenant principal) (on-time bool))
  (let
    (
      (profile (get-tenant-profile tenant))
      (new-score (if on-time
        (if (<= (+ (get reputation-score profile) u5) max-score)
          (+ (get reputation-score profile) u5)
          max-score)
        (if (>= (- (get reputation-score profile) u10) min-score)
          (- (get reputation-score profile) u10)
          min-score)
      ))
    )
    (map-set tenant-profiles
      { tenant: tenant }
      (merge profile {
        reputation-score: new-score,
        on-time-payments: (if on-time (+ (get on-time-payments profile) u1) (get on-time-payments profile)),
        late-payments: (if on-time (get late-payments profile) (+ (get late-payments profile) u1)),
        total-payments: (+ (get total-payments profile) u1)
      })
    )
    
    (ok true)
  )
)

(define-public (add-rental-history
  (tenant principal)
  (landlord principal)
  (property-id (string-ascii 64))
  (start-block uint)
  (end-block uint)
  (final-rating uint)
  (deposit-returned bool)
  (notes (string-utf8 256))
)
  (let
    (
      (history-counter (default-to { count: u0 } (map-get? tenant-history-counter { tenant: tenant })))
      (history-id (get count history-counter))
      (tenant-profile (get-tenant-profile tenant))
    )
    (asserts! (and (>= final-rating min-score) (<= final-rating max-score)) err-invalid-score)
    
    (map-set rental-history
      { tenant: tenant, history-id: history-id }
      {
        landlord: landlord,
        property-id: property-id,
        start-block: start-block,
        end-block: end-block,
        final-rating: final-rating,
        deposit-returned: deposit-returned,
        notes: notes
      }
    )
    
    (map-set tenant-history-counter
      { tenant: tenant }
      { count: (+ history-id u1) }
    )
    
    ;; Update tenant profile
    (map-set tenant-profiles
      { tenant: tenant }
      (merge tenant-profile {
        total-leases: (+ (get total-leases tenant-profile) u1)
      })
    )
    
    (ok history-id)
  )
)

(define-public (submit-verification
  (subject principal)
  (verification-type (string-ascii 32))
  (score-impact uint)
  (is-tenant bool)
)
  (let
    (
      (verification-id (var-get verification-nonce))
    )
    (map-set verification-records
      { verification-id: verification-id }
      {
        subject: subject,
        verification-type: verification-type,
        verified-by: tx-sender,
        timestamp: stacks-block-height,
        score-impact: score-impact,
        is-tenant: is-tenant
      }
    )
    
    (if is-tenant
      (let
        (
          (profile (get-tenant-profile subject))
          (new-score (if (<= (+ (get reputation-score profile) score-impact) max-score)
            (+ (get reputation-score profile) score-impact)
            max-score))
        )
        (map-set tenant-profiles
          { tenant: subject }
          (merge profile {
            verified: true,
            verification-timestamp: (some stacks-block-height),
            reputation-score: new-score
          })
        )
      )
      (let
        (
          (profile (get-landlord-profile subject))
          (new-score (if (<= (+ (get reputation-score profile) score-impact) max-score)
            (+ (get reputation-score profile) score-impact)
            max-score))
        )
        (map-set landlord-profiles
          { landlord: subject }
          (merge profile {
            verified: true,
            verification-timestamp: (some stacks-block-height),
            reputation-score: new-score
          })
        )
      )
    )
    
    (var-set verification-nonce (+ verification-id u1))
    (ok verification-id)
  )
)

(define-public (file-dispute
  (tenant principal)
  (landlord principal)
  (lease-id uint)
  (reason (string-utf8 256))
  (evidence-hash (string-ascii 64))
)
  (let
    (
      (dispute-id (var-get dispute-nonce))
      (filed-by tx-sender)
    )
    (asserts! (or (is-eq filed-by tenant) (is-eq filed-by landlord)) err-unauthorized)
    
    (map-set disputes
      { dispute-id: dispute-id }
      {
        tenant: tenant,
        landlord: landlord,
        lease-id: lease-id,
        filed-by: filed-by,
        reason: reason,
        evidence-hash: evidence-hash,
        filed-at: stacks-block-height,
        resolved-at: none,
        resolution: u"",
        winner: none,
        arbitrator: none,
        status: "pending"
      }
    )
    
    (var-set dispute-nonce (+ dispute-id u1))
    (ok dispute-id)
  )
)

(define-public (submit-deposit-dispute-evidence
  (dispute-id uint)
  (amount-disputed uint)
  (tenant-evidence (string-ascii 64))
  (landlord-evidence (string-ascii 64))
  (photos-count uint)
)
  (let
    (
      (dispute-data (unwrap! (map-get? disputes { dispute-id: dispute-id }) err-not-found))
    )
    (asserts! (or
      (is-eq tx-sender (get tenant dispute-data))
      (is-eq tx-sender (get landlord dispute-data))
    ) err-unauthorized)
    (asserts! (is-eq (get status dispute-data) "pending") err-dispute-resolved)
    
    (map-set deposit-disputes
      { dispute-id: dispute-id }
      {
        amount-disputed: amount-disputed,
        tenant-evidence: tenant-evidence,
        landlord-evidence: landlord-evidence,
        photos-count: photos-count
      }
    )
    
    (ok true)
  )
)

(define-public (resolve-dispute
  (dispute-id uint)
  (winner principal)
  (resolution (string-utf8 256))
)
  (let
    (
      (dispute-data (unwrap! (map-get? disputes { dispute-id: dispute-id }) err-not-found))
      (tenant (get tenant dispute-data))
      (landlord (get landlord dispute-data))
      (tenant-profile (get-tenant-profile tenant))
      (landlord-profile (get-landlord-profile landlord))
    )
    (asserts! (is-eq (get status dispute-data) "pending") err-dispute-resolved)
    (asserts! (or (is-eq winner tenant) (is-eq winner landlord)) err-unauthorized)
    
    ;; Update dispute
    (map-set disputes
      { dispute-id: dispute-id }
      (merge dispute-data {
        resolved-at: (some stacks-block-height),
        resolution: resolution,
        winner: (some winner),
        arbitrator: (some tx-sender),
        status: "resolved"
      })
    )
    
    ;; Update landlord dispute stats
    (map-set landlord-profiles
      { landlord: landlord }
      (merge landlord-profile {
        total-disputes: (+ (get total-disputes landlord-profile) u1),
        disputes-won: (if (is-eq winner landlord)
          (+ (get disputes-won landlord-profile) u1)
          (get disputes-won landlord-profile)
        ),
        reputation-score: (if (is-eq winner landlord)
          (if (<= (+ (get reputation-score landlord-profile) u10) max-score)
            (+ (get reputation-score landlord-profile) u10)
            max-score)
          (if (>= (- (get reputation-score landlord-profile) u20) min-score)
            (- (get reputation-score landlord-profile) u20)
            min-score)
        )
      })
    )
    
    ;; Update tenant reputation based on outcome
    (map-set tenant-profiles
      { tenant: tenant }
      (merge tenant-profile {
        reputation-score: (if (is-eq winner tenant)
          (if (<= (+ (get reputation-score tenant-profile) u10) max-score)
            (+ (get reputation-score tenant-profile) u10)
            max-score)
          (if (>= (- (get reputation-score tenant-profile) u15) min-score)
            (- (get reputation-score tenant-profile) u15)
            min-score)
        )
      })
    )
    
    (ok true)
  )
)

(define-public (award-renewal-bonus (tenant principal))
  (let
    (
      (profile (get-tenant-profile tenant))
      (incentive-record (default-to
        { total-incentives: u0, deposit-discounts: u0, renewal-bonuses: u0, last-incentive-block: u0 }
        (map-get? incentive-records { tenant: tenant })
      ))
    )
    (map-set tenant-profiles
      { tenant: tenant }
      (merge profile {
        reputation-score: (if (<= (+ (get reputation-score profile) renewal-bonus) max-score)
          (+ (get reputation-score profile) renewal-bonus)
          max-score)
      })
    )
    
    (map-set incentive-records
      { tenant: tenant }
      (merge incentive-record {
        total-incentives: (+ (get total-incentives incentive-record) renewal-bonus),
        renewal-bonuses: (+ (get renewal-bonuses incentive-record) u1),
        last-incentive-block: stacks-block-height
      })
    )
    
    (ok true)
  )
)

(define-public (update-landlord-responsiveness
  (landlord principal)
  (response-time-blocks uint)
  (fair-treatment-rating uint)
)
  (let
    (
      (profile (get-landlord-profile landlord))
    )
    (asserts! (and (>= fair-treatment-rating min-score) (<= fair-treatment-rating max-score)) err-invalid-score)
    
    (map-set landlord-profiles
      { landlord: landlord }
      (merge profile {
        maintenance-response-time: response-time-blocks,
        fair-treatment-score: fair-treatment-rating,
        reputation-score: (if (<= response-time-blocks u144) ;; ~1 day
          (if (<= (+ (get reputation-score profile) u5) max-score)
            (+ (get reputation-score profile) u5)
            max-score)
          (get reputation-score profile)
        )
      })
    )
    
    (ok true)
  )
)


;; title: tenant-screening-and-reputation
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

