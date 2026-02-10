;; Telemedicine Access Token System
;; A smart contract for tokenized healthcare consultations between providers and patients

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-amount (err u104))
(define-constant err-token-expired (err u105))
(define-constant err-token-used (err u106))
(define-constant err-insufficient-balance (err u107))
(define-constant err-provider-not-active (err u108))
(define-constant err-invalid-status (err u109))
(define-constant err-refund-window-expired (err u110))
(define-constant err-already-completed (err u111))
(define-constant err-consultation-not-found (err u112))

;; Platform fee percentage (5% = 500 basis points)
(define-constant platform-fee-bps u500)
(define-constant basis-points u10000)

;; Refund window in blocks (approximately 24 hours)
(define-constant refund-window u144)

;; Token expiration in blocks (approximately 30 days)
(define-constant token-expiration-blocks u4320)

;; Data Variables
(define-data-var next-provider-id uint u1)
(define-data-var next-token-id uint u1)
(define-data-var next-consultation-id uint u1)
(define-data-var platform-treasury uint u0)
(define-data-var total-consultations-completed uint u0)
(define-data-var platform-paused bool false)

;; Provider Status Types
(define-constant status-pending u1)
(define-constant status-active u2)
(define-constant status-suspended u3)
(define-constant status-inactive u4)

;; Token Status Types
(define-constant token-status-available u1)
(define-constant token-status-scheduled u2)
(define-constant token-status-used u3)
(define-constant token-status-refunded u4)
(define-constant token-status-expired u5)

;; Data Maps

;; Provider registry with comprehensive profile information
(define-map providers
  { provider-id: uint }
  {
    wallet: principal,
    consultation-rate: uint,
    specialty: (string-ascii 50),
    total-consultations: uint,
    total-earnings: uint,
    available-balance: uint,
    status: uint,
    registration-block: uint,
    rating-sum: uint,
    rating-count: uint
  }
)

;; Map provider wallet to provider ID for reverse lookup
(define-map provider-wallet-to-id
  { wallet: principal }
  { provider-id: uint }
)

;; Access token registry with metadata
(define-map access-tokens
  { token-id: uint }
  {
    provider-id: uint,
    patient: principal,
    purchase-price: uint,
    purchase-block: uint,
    expiration-block: uint,
    status: uint,
    consultation-id: (optional uint)
  }
)

;; Consultation records
(define-map consultations
  { consultation-id: uint }
  {
    provider-id: uint,
    patient: principal,
    token-id: uint,
    scheduled-block: uint,
    completion-block: (optional uint),
    consultation-type: (string-ascii 30),
    payment-amount: uint,
    is-completed: bool
  }
)

;; Patient token ownership tracking
(define-map patient-tokens
  { patient: principal, token-id: uint }
  { owned: bool }
)

;; Provider ratings from patients
(define-map consultation-ratings
  { consultation-id: uint }
  { rating: uint, feedback: (string-ascii 200) }
)

;; Read-Only Functions

;; Get provider information by ID
(define-read-only (get-provider-info (provider-id uint))
  (ok (map-get? providers { provider-id: provider-id }))
)

;; Get provider ID from wallet address
(define-read-only (get-provider-id-by-wallet (wallet principal))
  (ok (map-get? provider-wallet-to-id { wallet: wallet }))
)

;; Get token details
(define-read-only (get-token-details (token-id uint))
  (ok (map-get? access-tokens { token-id: token-id }))
)

;; Get consultation details
(define-read-only (get-consultation-info (consultation-id uint))
  (ok (map-get? consultations { consultation-id: consultation-id }))
)

;; Check if patient owns a token
(define-read-only (check-token-ownership (patient principal) (token-id uint))
  (default-to false (get owned (map-get? patient-tokens { patient: patient, token-id: token-id })))
)

;; Calculate platform fee for a given amount
(define-read-only (calculate-platform-fee (amount uint))
  (ok (/ (* amount platform-fee-bps) basis-points))
)

;; Get provider rating average
(define-read-only (get-provider-rating (provider-id uint))
  (match (map-get? providers { provider-id: provider-id })
    provider-data
      (if (> (get rating-count provider-data) u0)
        (ok (/ (get rating-sum provider-data) (get rating-count provider-data)))
        (ok u0)
      )
    (err err-not-found)
  )
)

;; Get total platform statistics
(define-read-only (get-platform-stats)
  (ok {
    total-consultations: (var-get total-consultations-completed),
    platform-treasury: (var-get platform-treasury),
    next-provider-id: (var-get next-provider-id),
    next-token-id: (var-get next-token-id),
    is-paused: (var-get platform-paused)
  })
)

;; Check if token is valid and available
(define-read-only (is-token-valid (token-id uint))
  (match (map-get? access-tokens { token-id: token-id })
    token-data
      (ok (and
        (is-eq (get status token-data) token-status-available)
        (< stacks-block-height (get expiration-block token-data))
      ))
    (ok false)
  )
)

;; Public Functions

;; Provider registration
(define-public (register-provider (consultation-rate uint) (specialty (string-ascii 50)))
  (let
    (
      (provider-id (var-get next-provider-id))
      (caller tx-sender)
    )
    ;; Validate inputs
    (asserts! (> consultation-rate u0) err-invalid-amount)
    (asserts! (is-none (map-get? provider-wallet-to-id { wallet: caller })) err-already-exists)
    (asserts! (not (var-get platform-paused)) err-invalid-status)
    
    ;; Create provider record
    (map-set providers
      { provider-id: provider-id }
      {
        wallet: caller,
        consultation-rate: consultation-rate,
        specialty: specialty,
        total-consultations: u0,
        total-earnings: u0,
        available-balance: u0,
        status: status-pending,
        registration-block: stacks-block-height,
        rating-sum: u0,
        rating-count: u0
      }
    )
    
    ;; Map wallet to provider ID
    (map-set provider-wallet-to-id
      { wallet: caller }
      { provider-id: provider-id }
    )
    
    ;; Increment provider counter
    (var-set next-provider-id (+ provider-id u1))
    (ok provider-id)
  )
)

;; Admin function to approve provider
(define-public (approve-provider (provider-id uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (match (map-get? providers { provider-id: provider-id })
      provider-data
        (begin
          (map-set providers
            { provider-id: provider-id }
            (merge provider-data { status: status-active })
          )
          (ok true)
        )
      err-not-found
    )
  )
)

;; Update consultation rate
(define-public (update-consultation-rate (new-rate uint))
  (let
    (
      (provider-id-result (map-get? provider-wallet-to-id { wallet: tx-sender }))
    )
    (asserts! (> new-rate u0) err-invalid-amount)
    (match provider-id-result
      provider-record
        (let ((provider-id (get provider-id provider-record)))
          (match (map-get? providers { provider-id: provider-id })
            provider-data
              (begin
                (asserts! (is-eq (get status provider-data) status-active) err-provider-not-active)
                (map-set providers
                  { provider-id: provider-id }
                  (merge provider-data { consultation-rate: new-rate })
                )
                (ok true)
              )
            err-not-found
          )
        )
      err-not-found
    )
  )
)

;; Purchase consultation access token
(define-public (purchase-token (provider-id uint))
  (let
    (
      (token-id (var-get next-token-id))
      (patient tx-sender)
    )
    (match (map-get? providers { provider-id: provider-id })
      provider-data
        (let
          (
            (consultation-rate (get consultation-rate provider-data))
            (platform-fee (unwrap! (calculate-platform-fee consultation-rate) err-invalid-amount))
            (provider-payment (- consultation-rate platform-fee))
          )
          ;; Validate provider is active
          (asserts! (is-eq (get status provider-data) status-active) err-provider-not-active)
          (asserts! (not (var-get platform-paused)) err-invalid-status)
          
          ;; Transfer payment from patient
          (try! (stx-transfer? consultation-rate patient (as-contract tx-sender)))
          
          ;; Create access token
          (map-set access-tokens
            { token-id: token-id }
            {
              provider-id: provider-id,
              patient: patient,
              purchase-price: consultation-rate,
              purchase-block: stacks-block-height,
              expiration-block: (+ stacks-block-height token-expiration-blocks),
              status: token-status-available,
              consultation-id: none
            }
          )
          
          ;; Set token ownership
          (map-set patient-tokens
            { patient: patient, token-id: token-id }
            { owned: true }
          )
          
          ;; Update provider balance
          (map-set providers
            { provider-id: provider-id }
            (merge provider-data { available-balance: (+ (get available-balance provider-data) provider-payment) })
          )
          
          ;; Update platform treasury
          (var-set platform-treasury (+ (var-get platform-treasury) platform-fee))
          
          ;; Increment token counter
          (var-set next-token-id (+ token-id u1))
          (ok token-id)
        )
      err-not-found
    )
  )
)

;; Schedule consultation with token
(define-public (schedule-consultation (token-id uint) (consultation-type (string-ascii 30)))
  (let
    (
      (consultation-id (var-get next-consultation-id))
      (patient tx-sender)
    )
    (match (map-get? access-tokens { token-id: token-id })
      token-data
        (begin
          ;; Validate token ownership and status
          (asserts! (is-eq (get patient token-data) patient) err-unauthorized)
          (asserts! (is-eq (get status token-data) token-status-available) err-token-used)
          (asserts! (< stacks-block-height (get expiration-block token-data)) err-token-expired)
          
          ;; Create consultation record
          (map-set consultations
            { consultation-id: consultation-id }
            {
              provider-id: (get provider-id token-data),
              patient: patient,
              token-id: token-id,
              scheduled-block: stacks-block-height,
              completion-block: none,
              consultation-type: consultation-type,
              payment-amount: (get purchase-price token-data),
              is-completed: false
            }
          )
          
          ;; Update token status
          (map-set access-tokens
            { token-id: token-id }
            (merge token-data {
              status: token-status-scheduled,
              consultation-id: (some consultation-id)
            })
          )
          
          ;; Increment consultation counter
          (var-set next-consultation-id (+ consultation-id u1))
          (ok consultation-id)
        )
      err-not-found
    )
  )
)

;; Complete consultation (provider only)
(define-public (complete-consultation (consultation-id uint))
  (let
    (
      (provider-id-result (map-get? provider-wallet-to-id { wallet: tx-sender }))
    )
    (match provider-id-result
      provider-record
        (let ((provider-id (get provider-id provider-record)))
          (match (map-get? consultations { consultation-id: consultation-id })
            consultation-data
              (begin
                ;; Validate provider authorization
                (asserts! (is-eq (get provider-id consultation-data) provider-id) err-unauthorized)
                (asserts! (not (get is-completed consultation-data)) err-already-completed)
                
                ;; Update consultation as completed
                (map-set consultations
                  { consultation-id: consultation-id }
                  (merge consultation-data {
                    completion-block: (some stacks-block-height),
                    is-completed: true
                  })
                )
                
                ;; Update token status
                (map-set access-tokens
                  { token-id: (get token-id consultation-data) }
                  (merge (unwrap! (map-get? access-tokens { token-id: (get token-id consultation-data) }) err-not-found)
                    { status: token-status-used }
                  )
                )
                
                ;; Update provider statistics
                (match (map-get? providers { provider-id: provider-id })
                  provider-data
                    (map-set providers
                      { provider-id: provider-id }
                      (merge provider-data {
                        total-consultations: (+ (get total-consultations provider-data) u1),
                        total-earnings: (+ (get total-earnings provider-data) (get payment-amount consultation-data))
                      })
                    )
                  false
                )
                
                ;; Increment global consultation counter
                (var-set total-consultations-completed (+ (var-get total-consultations-completed) u1))
                (ok true)
              )
            err-consultation-not-found
          )
        )
      err-not-found
    )
  )
)

;; Provider withdrawal of earnings
(define-public (withdraw-earnings (amount uint))
  (let
    (
      (provider-id-result (map-get? provider-wallet-to-id { wallet: tx-sender }))
    )
    (match provider-id-result
      provider-record
        (let ((provider-id (get provider-id provider-record)))
          (match (map-get? providers { provider-id: provider-id })
            provider-data
              (begin
                (asserts! (>= (get available-balance provider-data) amount) err-insufficient-balance)
                (asserts! (> amount u0) err-invalid-amount)
                
                ;; Transfer funds from contract to provider
                (try! (as-contract (stx-transfer? amount tx-sender (get wallet provider-data))))
                
                ;; Update provider balance
                (map-set providers
                  { provider-id: provider-id }
                  (merge provider-data { available-balance: (- (get available-balance provider-data) amount) })
                )
                (ok amount)
              )
            err-not-found
          )
        )
      err-not-found
    )
  )
)

;; Request refund for unused token
(define-public (request-refund (token-id uint))
  (let
    (
      (patient tx-sender)
    )
    (match (map-get? access-tokens { token-id: token-id })
      token-data
        (begin
          ;; Validate token ownership and status
          (asserts! (is-eq (get patient token-data) patient) err-unauthorized)
          (asserts! (is-eq (get status token-data) token-status-available) err-token-used)
          (asserts! (< (- stacks-block-height (get purchase-block token-data)) refund-window) err-refund-window-expired)
          
          (let
            (
              (refund-amount (get purchase-price token-data))
              (platform-fee (unwrap! (calculate-platform-fee refund-amount) err-invalid-amount))
              (provider-refund (- refund-amount platform-fee))
            )
            ;; Update token status
            (map-set access-tokens
              { token-id: token-id }
              (merge token-data { status: token-status-refunded })
            )
            
            ;; Adjust provider balance
            (match (map-get? providers { provider-id: (get provider-id token-data) })
              provider-data
                (map-set providers
                  { provider-id: (get provider-id token-data) }
                  (merge provider-data { available-balance: (- (get available-balance provider-data) provider-refund) })
                )
              false
            )
            
            ;; Refund patient (minus platform fee)
            (try! (as-contract (stx-transfer? provider-refund tx-sender patient)))
            (ok refund-amount)
          )
        )
      err-not-found
    )
  )
)

;; Rate provider after consultation
(define-public (rate-provider (consultation-id uint) (rating uint) (feedback (string-ascii 200)))
  (begin
    (asserts! (<= rating u5) err-invalid-amount)
    (asserts! (>= rating u1) err-invalid-amount)
    
    (match (map-get? consultations { consultation-id: consultation-id })
      consultation-data
        (begin
          ;; Validate patient authorization
          (asserts! (is-eq (get patient consultation-data) tx-sender) err-unauthorized)
          (asserts! (get is-completed consultation-data) err-invalid-status)
          
          ;; Store rating
          (map-set consultation-ratings
            { consultation-id: consultation-id }
            { rating: rating, feedback: feedback }
          )
          
          ;; Update provider rating statistics
          (match (map-get? providers { provider-id: (get provider-id consultation-data) })
            provider-data
              (begin
                (map-set providers
                  { provider-id: (get provider-id consultation-data) }
                  (merge provider-data {
                    rating-sum: (+ (get rating-sum provider-data) rating),
                    rating-count: (+ (get rating-count provider-data) u1)
                  })
                )
                (ok true)
              )
            err-not-found
          )
        )
      err-consultation-not-found
    )
  )
)

;; Transfer token to another patient
(define-public (transfer-token (token-id uint) (recipient principal))
  (let
    (
      (sender tx-sender)
    )
    (match (map-get? access-tokens { token-id: token-id })
      token-data
        (begin
          ;; Validate ownership and token status
          (asserts! (is-eq (get patient token-data) sender) err-unauthorized)
          (asserts! (is-eq (get status token-data) token-status-available) err-token-used)
          (asserts! (< stacks-block-height (get expiration-block token-data)) err-token-expired)
          
          ;; Update token ownership
          (map-set access-tokens
            { token-id: token-id }
            (merge token-data { patient: recipient })
          )
          
          ;; Update ownership records
          (map-set patient-tokens
            { patient: sender, token-id: token-id }
            { owned: false }
          )
          (map-set patient-tokens
            { patient: recipient, token-id: token-id }
            { owned: true }
          )
          
          (ok true)
        )
      err-not-found
    )
  )
)

;; Admin function to pause platform
(define-public (toggle-platform-pause)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set platform-paused (not (var-get platform-paused)))
    (ok (var-get platform-paused))
  )
)

;; Admin function to withdraw platform fees
(define-public (withdraw-platform-fees (amount uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= amount (var-get platform-treasury)) err-insufficient-balance)
    (try! (as-contract (stx-transfer? amount tx-sender contract-owner)))
    (var-set platform-treasury (- (var-get platform-treasury) amount))
    (ok amount)
  )
)

