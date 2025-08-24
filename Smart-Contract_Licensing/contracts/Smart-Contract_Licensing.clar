;; Smart Contract for Intellectual Property Licensing


;; Contract constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_NOT_FOUND (err u101))
(define-constant ERR_ALREADY_EXISTS (err u102))
(define-constant ERR_INVALID_AMOUNT (err u103))
(define-constant ERR_LICENSE_EXPIRED (err u104))
(define-constant ERR_INSUFFICIENT_PAYMENT (err u105))
(define-constant ERR_INVALID_LICENSE_TYPE (err u106))

;; Data variables
(define-data-var contract-uri (string-ascii 256) "")
(define-data-var total-ips uint u0)
(define-data-var total-licenses uint u0)
(define-data-var current-timestamp uint u0)

;; IP Asset structure
(define-map ip-assets
  { ip-id: uint }
  {
    owner: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    category: (string-ascii 50),
    price-per-license: uint,
    royalty-percentage: uint,
    is-active: bool,
    created-timestamp: uint
  }
)

;; License structure
(define-map licenses
  { license-id: uint }
  {
    ip-id: uint,
    licensee: principal,
    license-type: (string-ascii 20),
    duration-days: uint,
    amount-paid: uint,
    start-timestamp: uint,
    end-timestamp: uint,
    is-active: bool,
    terms: (string-ascii 200)
  }
)

;; Revenue tracking
(define-map ip-revenues
  { ip-id: uint }
  {
    total-earned: uint,
    total-licenses: uint,
    last-payment-timestamp: uint
  }
)

;; User IP ownership tracking
(define-map user-ips
  { owner: principal, ip-id: uint }
  { is-owner: bool }
)

;; User license tracking
(define-map user-licenses
  { licensee: principal, license-id: uint }
  { has-license: bool }
)

;; License types with different pricing multipliers
(define-map license-types
  { type-name: (string-ascii 20) }
  {
    multiplier: uint,
    max-duration-days: uint,
    is-active: bool
  }
)

;; Timestamp tracking for contract operations
(define-map operation-timestamps
  { operation-id: uint }
  { timestamp: uint }
)

;; Initialize license types
(map-set license-types { type-name: "BASIC" } { multiplier: u1, max-duration-days: u365, is-active: true })
(map-set license-types { type-name: "PREMIUM" } { multiplier: u3, max-duration-days: u730, is-active: true })
(map-set license-types { type-name: "EXCLUSIVE" } { multiplier: u10, max-duration-days: u1825, is-active: true })
(map-set license-types { type-name: "PERPETUAL" } { multiplier: u50, max-duration-days: u36500, is-active: true })

;; Helper function to increment timestamp
(define-private (increment-timestamp)
  (let ((current (var-get current-timestamp)))
    (var-set current-timestamp (+ current u1))
    (+ current u1)
  )
)

;; Helper function to calculate end timestamp
(define-private (calculate-end-timestamp (start-timestamp uint) (duration-days uint))
  (+ start-timestamp (* duration-days u86400)) ;; 86400 seconds in a day
)

;; Register new IP asset
(define-public (register-ip
  (title (string-ascii 100))
  (description (string-ascii 500))
  (category (string-ascii 50))
  (price-per-license uint)
  (royalty-percentage uint)
)
  (let
    (
      (new-ip-id (+ (var-get total-ips) u1))
      (caller tx-sender)
      (current-time (increment-timestamp))
    )
    (asserts! (> price-per-license u0) ERR_INVALID_AMOUNT)
    (asserts! (<= royalty-percentage u100) ERR_INVALID_AMOUNT)
    
    ;; Store IP asset
    (map-set ip-assets
      { ip-id: new-ip-id }
      {
        owner: caller,
        title: title,
        description: description,
        category: category,
        price-per-license: price-per-license,
        royalty-percentage: royalty-percentage,
        is-active: true,
        created-timestamp: current-time
      }
    )
    
    ;; Initialize revenue tracking
    (map-set ip-revenues
      { ip-id: new-ip-id }
      {
        total-earned: u0,
        total-licenses: u0,
        last-payment-timestamp: u0
      }
    )
    
    ;; Track user ownership
    (map-set user-ips
      { owner: caller, ip-id: new-ip-id }
      { is-owner: true }
    )
    
    ;; Record operation timestamp
    (map-set operation-timestamps
      { operation-id: new-ip-id }
      { timestamp: current-time }
    )
    
    ;; Update total IPs
    (var-set total-ips new-ip-id)
    
    (ok new-ip-id)
  )
)

;; Purchase license for IP
(define-public (purchase-license
  (ip-id uint)
  (license-type (string-ascii 20))
  (duration-days uint)
  (terms (string-ascii 200))
)
  (let
    (
      (ip-data (unwrap! (map-get? ip-assets { ip-id: ip-id }) ERR_NOT_FOUND))
      (type-data (unwrap! (map-get? license-types { type-name: license-type }) ERR_INVALID_LICENSE_TYPE))
      (new-license-id (+ (var-get total-licenses) u1))
      (caller tx-sender)
      (base-price (get price-per-license ip-data))
      (multiplier (get multiplier type-data))
      (max-duration (get max-duration-days type-data))
      (total-cost (* base-price multiplier))
      (start-time (increment-timestamp))
      (end-time (calculate-end-timestamp start-time duration-days))
    )
    
    ;; Validations
    (asserts! (get is-active ip-data) ERR_NOT_FOUND)
    (asserts! (get is-active type-data) ERR_INVALID_LICENSE_TYPE)
    (asserts! (<= duration-days max-duration) ERR_INVALID_AMOUNT)
    (asserts! (not (is-eq caller (get owner ip-data))) ERR_UNAUTHORIZED)
    (asserts! (> duration-days u0) ERR_INVALID_AMOUNT)
    
    ;; Transfer payment to IP owner
    (try! (stx-transfer? total-cost caller (get owner ip-data)))
    
    ;; Create license
    (map-set licenses
      { license-id: new-license-id }
      {
        ip-id: ip-id,
        licensee: caller,
        license-type: license-type,
        duration-days: duration-days,
        amount-paid: total-cost,
        start-timestamp: start-time,
        end-timestamp: end-time,
        is-active: true,
        terms: terms
      }
    )
    
    ;; Update revenue tracking
    (let
      (
        (current-revenue (default-to 
          { total-earned: u0, total-licenses: u0, last-payment-timestamp: u0 }
          (map-get? ip-revenues { ip-id: ip-id })
        ))
      )
      (map-set ip-revenues
        { ip-id: ip-id }
        {
          total-earned: (+ (get total-earned current-revenue) total-cost),
          total-licenses: (+ (get total-licenses current-revenue) u1),
          last-payment-timestamp: start-time
        }
      )
    )
    
    ;; Track user license
    (map-set user-licenses
      { licensee: caller, license-id: new-license-id }
      { has-license: true }
    )
    
    ;; Update total licenses
    (var-set total-licenses new-license-id)
    
    (ok new-license-id)
  )
)

;; Check if license is still active based on manual validation
(define-public (validate-license (license-id uint))
  (let
    (
      (license-data (unwrap! (map-get? licenses { license-id: license-id }) ERR_NOT_FOUND))
      (caller tx-sender)
    )
    ;; Only licensee or IP owner can validate
    (asserts! 
      (or 
        (is-eq caller (get licensee license-data))
        (is-license-owner caller (get ip-id license-data))
      ) 
      ERR_UNAUTHORIZED
    )
    
    (ok (get is-active license-data))
  )
)

;; Helper function to check if caller is IP owner
(define-private (is-license-owner (caller principal) (ip-id uint))
  (match (map-get? ip-assets { ip-id: ip-id })
    ip-data (is-eq caller (get owner ip-data))
    false
  )
)

;; Renew existing license
(define-public (renew-license 
  (license-id uint)
  (additional-days uint)
)
  (let
    (
      (license-data (unwrap! (map-get? licenses { license-id: license-id }) ERR_NOT_FOUND))
      (ip-data (unwrap! (map-get? ip-assets { ip-id: (get ip-id license-data) }) ERR_NOT_FOUND))
      (type-data (unwrap! (map-get? license-types { type-name: (get license-type license-data) }) ERR_INVALID_LICENSE_TYPE))
      (caller tx-sender)
      (base-price (get price-per-license ip-data))
      (multiplier (get multiplier type-data))
      (renewal-cost (* base-price multiplier))
      (current-time (increment-timestamp))
      (new-end-time (+ (get end-timestamp license-data) (* additional-days u86400)))
    )
    
    ;; Validations
    (asserts! (is-eq caller (get licensee license-data)) ERR_UNAUTHORIZED)
    (asserts! (get is-active license-data) ERR_NOT_FOUND)
    (asserts! (> additional-days u0) ERR_INVALID_AMOUNT)
    
    ;; Transfer payment
    (try! (stx-transfer? renewal-cost caller (get owner ip-data)))
    
    ;; Update license
    (map-set licenses
      { license-id: license-id }
      (merge license-data {
        duration-days: (+ (get duration-days license-data) additional-days),
        amount-paid: (+ (get amount-paid license-data) renewal-cost),
        end-timestamp: new-end-time
      })
    )
    
    ;; Update revenue tracking
    (let
      (
        (current-revenue (unwrap! (map-get? ip-revenues { ip-id: (get ip-id license-data) }) ERR_NOT_FOUND))
      )
      (map-set ip-revenues
        { ip-id: (get ip-id license-data) }
        (merge current-revenue {
          total-earned: (+ (get total-earned current-revenue) renewal-cost),
          last-payment-timestamp: current-time
        })
      )
    )
    
    (ok true)
  )
)

;; Manually expire license (can be called by licensee or IP owner)
(define-public (expire-license (license-id uint))
  (let
    (
      (license-data (unwrap! (map-get? licenses { license-id: license-id }) ERR_NOT_FOUND))
      (caller tx-sender)
    )
    (asserts! 
      (or 
        (is-eq caller (get licensee license-data))
        (is-license-owner caller (get ip-id license-data))
      ) 
      ERR_UNAUTHORIZED
    )
    
    (map-set licenses
      { license-id: license-id }
      (merge license-data { is-active: false })
    )
    
    (ok true)
  )
)

;; Deactivate IP (only owner)
(define-public (deactivate-ip (ip-id uint))
  (let
    (
      (ip-data (unwrap! (map-get? ip-assets { ip-id: ip-id }) ERR_NOT_FOUND))
      (caller tx-sender)
    )
    (asserts! (is-eq caller (get owner ip-data)) ERR_UNAUTHORIZED)
    
    (map-set ip-assets
      { ip-id: ip-id }
      (merge ip-data { is-active: false })
    )
    
    (ok true)
  )
)

;; Transfer IP ownership
(define-public (transfer-ip-ownership 
  (ip-id uint)
  (new-owner principal)
)
  (let
    (
      (ip-data (unwrap! (map-get? ip-assets { ip-id: ip-id }) ERR_NOT_FOUND))
      (caller tx-sender)
    )
    (asserts! (is-eq caller (get owner ip-data)) ERR_UNAUTHORIZED)
    (asserts! (not (is-eq caller new-owner)) ERR_INVALID_AMOUNT)
    
    ;; Update IP ownership
    (map-set ip-assets
      { ip-id: ip-id }
      (merge ip-data { owner: new-owner })
    )
    
    ;; Update ownership tracking
    (map-delete user-ips { owner: caller, ip-id: ip-id })
    (map-set user-ips
      { owner: new-owner, ip-id: ip-id }
      { is-owner: true }
    )
    
    (ok true)
  )
)

;; Update license pricing (only IP owner)
(define-public (update-ip-pricing
  (ip-id uint)
  (new-price uint)
  (new-royalty uint)
)
  (let
    (
      (ip-data (unwrap! (map-get? ip-assets { ip-id: ip-id }) ERR_NOT_FOUND))
      (caller tx-sender)
    )
    (asserts! (is-eq caller (get owner ip-data)) ERR_UNAUTHORIZED)
    (asserts! (> new-price u0) ERR_INVALID_AMOUNT)
    (asserts! (<= new-royalty u100) ERR_INVALID_AMOUNT)
    
    (map-set ip-assets
      { ip-id: ip-id }
      (merge ip-data {
        price-per-license: new-price,
        royalty-percentage: new-royalty
      })
    )
    
    (ok true)
  )
)

;; Read-only functions

;; Get IP asset details
(define-read-only (get-ip-asset (ip-id uint))
  (map-get? ip-assets { ip-id: ip-id })
)

;; Get license details
(define-read-only (get-license (license-id uint))
  (map-get? licenses { license-id: license-id })
)

;; Get IP revenue stats
(define-read-only (get-ip-revenue (ip-id uint))
  (map-get? ip-revenues { ip-id: ip-id })
)

;; Check if user owns IP
(define-read-only (is-ip-owner (owner principal) (ip-id uint))
  (default-to false (get is-owner (map-get? user-ips { owner: owner, ip-id: ip-id })))
)

;; Check if user has license
(define-read-only (has-license (licensee principal) (license-id uint))
  (default-to false (get has-license (map-get? user-licenses { licensee: licensee, license-id: license-id })))
)

;; Get total IPs registered
(define-read-only (get-total-ips)
  (var-get total-ips)
)

;; Get total licenses issued
(define-read-only (get-total-licenses)
  (var-get total-licenses)
)

;; Get license type details
(define-read-only (get-license-type (type-name (string-ascii 20)))
  (map-get? license-types { type-name: type-name })
)

;; Calculate license cost
(define-read-only (calculate-license-cost 
  (ip-id uint)
  (license-type (string-ascii 20))
)
  (match (map-get? ip-assets { ip-id: ip-id })
    ip-data
    (match (map-get? license-types { type-name: license-type })
      type-data
      (ok (* (get price-per-license ip-data) (get multiplier type-data)))
      ERR_INVALID_LICENSE_TYPE
    )
    ERR_NOT_FOUND
  )
)

;; Get current contract timestamp
(define-read-only (get-current-timestamp)
  (var-get current-timestamp)
)

;; Check license time remaining (returns duration in days)
(define-read-only (get-license-time-info (license-id uint))
  (match (map-get? licenses { license-id: license-id })
    license-data
    (ok {
      start-timestamp: (get start-timestamp license-data),
      end-timestamp: (get end-timestamp license-data),
      duration-days: (get duration-days license-data),
      is-active: (get is-active license-data)
    })
    ERR_NOT_FOUND
  )
)