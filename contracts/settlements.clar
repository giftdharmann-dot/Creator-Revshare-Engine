;; Settlements Contract
;; Revenue splits, fraud checks, and multi-currency payouts

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-not-authorized (err u200))
(define-constant err-invalid-amount (err u201))
(define-constant err-content-not-found (err u202))
(define-constant err-settlement-not-found (err u203))
(define-constant err-already-claimed (err u204))
(define-constant err-fraud-detected (err u205))
(define-constant err-below-threshold (err u206))
(define-constant err-unsupported-currency (err u207))
(define-constant err-rate-limit-exceeded (err u208))

;; Minimum payout threshold in basis points (100 = 1 STX)
(define-constant min-payout-threshold u100)

;; Maximum settlements per block to prevent spam
(define-constant max-settlements-per-block u10)

;; Data Variables
(define-data-var platform-operator principal contract-owner)
(define-data-var total-settlements-count uint u0)
(define-data-var total-revenue-processed uint u0)
(define-data-var settlements-this-block uint u0)
(define-data-var last-settlement-block uint u0)
(define-data-var platform-fee-bps uint u250) ;; 2.5% platform fee

;; Settlement record structure
(define-map settlements
    { settlement-id: (string-ascii 64) }
    {
        content-id: (string-ascii 64),
        total-amount: uint,
        currency: (string-ascii 10), ;; "STX", "USDA", "BTC"
        initiated-at: uint,
        initiated-by: principal,
        status: (string-ascii 20), ;; "pending", "completed", "disputed", "cancelled"
        platform-fee: uint,
        net-amount: uint
    }
)

;; Individual payout records
(define-map payouts
    { settlement-id: (string-ascii 64), recipient: principal }
    {
        amount: uint,
        weight: uint,
        claimed: bool,
        claimed-at: (optional uint),
        claim-tx: (optional (buff 32))
    }
)

;; Currency support tracking
(define-map supported-currencies
    { currency: (string-ascii 10) }
    { enabled: bool, min-amount: uint }
)

;; Fraud detection - track suspicious patterns
(define-map user-claim-history
    { user: principal, block-window: uint }
    { claim-count: uint, total-claimed: uint }
)

;; Settlement to content mapping
(define-map content-settlements
    { content-id: (string-ascii 64), settlement-id: (string-ascii 64) }
    { created-at: uint }
)

;; Dispute records
(define-map disputes
    { settlement-id: (string-ascii 64) }
    {
        disputed-by: principal,
        dispute-reason: (string-utf8 256),
        disputed-at: uint,
        resolved: bool,
        resolution: (optional (string-utf8 256))
    }
)

;; Initialize supported currencies
(map-set supported-currencies { currency: "STX" } { enabled: true, min-amount: u100 })
(map-set supported-currencies { currency: "USDA" } { enabled: true, min-amount: u100 })
(map-set supported-currencies { currency: "BTC" } { enabled: false, min-amount: u1000 })

;; Read-only functions

;; Get settlement details
(define-read-only (get-settlement (settlement-id (string-ascii 64)))
    (map-get? settlements { settlement-id: settlement-id })
)

;; Get payout details for a recipient
(define-read-only (get-payout (settlement-id (string-ascii 64)) (recipient principal))
    (map-get? payouts { settlement-id: settlement-id, recipient: recipient })
)

;; Check if currency is supported
(define-read-only (is-currency-supported (currency (string-ascii 10)))
    (match (map-get? supported-currencies { currency: currency })
        currency-data (get enabled currency-data)
        false
    )
)

;; Get platform fee in basis points
(define-read-only (get-platform-fee-bps)
    (ok (var-get platform-fee-bps))
)

;; Get total settlements count
(define-read-only (get-total-settlements-count)
    (ok (var-get total-settlements-count))
)

;; Get total revenue processed
(define-read-only (get-total-revenue-processed)
    (ok (var-get total-revenue-processed))
)

;; Check if user has claimed payout
(define-read-only (has-claimed (settlement-id (string-ascii 64)) (recipient principal))
    (match (get-payout settlement-id recipient)
        payout-data (ok (get claimed payout-data))
        (ok false)
    )
)

;; Get dispute information
(define-read-only (get-dispute (settlement-id (string-ascii 64)))
    (map-get? disputes { settlement-id: settlement-id })
)

;; Public functions

;; Create revenue settlement
(define-public (create-settlement
    (settlement-id (string-ascii 64))
    (content-id (string-ascii 64))
    (total-amount uint)
    (currency (string-ascii 10))
)
    (let
        (
            (caller tx-sender)
            (platform-fee (/ (* total-amount (var-get platform-fee-bps)) u10000))
            (net-amount (- total-amount platform-fee))
        )
        ;; Validations
        (asserts! (> total-amount min-payout-threshold) err-below-threshold)
        (asserts! (is-currency-supported currency) err-unsupported-currency)
        (asserts! (is-none (get-settlement settlement-id)) err-already-claimed)
        
        ;; Rate limiting
        (try! (check-rate-limit))
        
        ;; Fraud check
        (try! (fraud-check caller total-amount))
        
        ;; Create settlement record
        (map-set settlements
            { settlement-id: settlement-id }
            {
                content-id: content-id,
                total-amount: total-amount,
                currency: currency,
                initiated-at: stacks-block-height,
                initiated-by: caller,
                status: "pending",
                platform-fee: platform-fee,
                net-amount: net-amount
            }
        )
        
        ;; Link settlement to content
        (map-set content-settlements
            { content-id: content-id, settlement-id: settlement-id }
            { created-at: stacks-block-height }
        )
        
        ;; Increment counters
        (var-set total-settlements-count (+ (var-get total-settlements-count) u1))
        (var-set total-revenue-processed (+ (var-get total-revenue-processed) total-amount))
        
        (ok settlement-id)
    )
)

;; Distribute revenue to contributors based on attribution weights
(define-public (distribute-revenue
    (settlement-id (string-ascii 64))
    (recipients (list 20 { recipient: principal, weight: uint }))
)
    (let
        (
            (settlement-data (unwrap! (get-settlement settlement-id) err-settlement-not-found))
        )
        ;; Only initiator or platform operator can distribute
        (asserts! 
            (or 
                (is-eq tx-sender (get initiated-by settlement-data))
                (is-eq tx-sender (var-get platform-operator))
            )
            err-not-authorized
        )
        
        ;; Must be pending
        (asserts! (is-eq (get status settlement-data) "pending") err-not-authorized)
        
        ;; Calculate and set payouts for each recipient
        (unwrap! (process-recipients settlement-id (get net-amount settlement-data) recipients) err-invalid-amount)
        
        ;; Update settlement status
        (map-set settlements
            { settlement-id: settlement-id }
            (merge settlement-data { status: "completed" })
        )
        
        (ok true)
    )
)

;; Process recipients list and create payout records
(define-private (process-recipients
    (settlement-id (string-ascii 64))
    (net-amount uint)
    (recipients (list 20 { recipient: principal, weight: uint }))
)
    (begin
        (fold process-single-recipient recipients { settlement-id: settlement-id, net-amount: net-amount, success: true })
        (ok true)
    )
)

;; Process a single recipient
(define-private (process-single-recipient
    (recipient-data { recipient: principal, weight: uint })
    (context { settlement-id: (string-ascii 64), net-amount: uint, success: bool })
)
    (let
        (
            (payout-amount (/ (* (get net-amount context) (get weight recipient-data)) u10000))
        )
        ;; Create payout record
        (map-set payouts
            { settlement-id: (get settlement-id context), recipient: (get recipient recipient-data) }
            {
                amount: payout-amount,
                weight: (get weight recipient-data),
                claimed: false,
                claimed-at: none,
                claim-tx: none
            }
        )
        context
    )
)

;; Claim payout
(define-public (claim-payout (settlement-id (string-ascii 64)))
    (let
        (
            (caller tx-sender)
            (payout-data (unwrap! (get-payout settlement-id caller) err-content-not-found))
            (settlement-data (unwrap! (get-settlement settlement-id) err-settlement-not-found))
        )
        ;; Validations
        (asserts! (not (get claimed payout-data)) err-already-claimed)
        (asserts! (is-eq (get status settlement-data) "completed") err-not-authorized)
        
        ;; Mark as claimed
        (map-set payouts
            { settlement-id: settlement-id, recipient: caller }
            (merge payout-data {
                claimed: true,
                claimed-at: (some stacks-block-height),
                claim-tx: none
            })
        )
        
        ;; Update claim history for fraud detection
        (update-claim-history caller (get amount payout-data))
        
        (ok (get amount payout-data))
    )
)

;; File dispute for a settlement
(define-public (file-dispute
    (settlement-id (string-ascii 64))
    (dispute-reason (string-utf8 256))
)
    (let
        (
            (settlement-data (unwrap! (get-settlement settlement-id) err-settlement-not-found))
        )
        ;; Only recipients can file disputes
        (asserts! (is-some (get-payout settlement-id tx-sender)) err-not-authorized)
        
        ;; Create dispute record
        (map-set disputes
            { settlement-id: settlement-id }
            {
                disputed-by: tx-sender,
                dispute-reason: dispute-reason,
                disputed-at: stacks-block-height,
                resolved: false,
                resolution: none
            }
        )
        
        ;; Update settlement status
        (map-set settlements
            { settlement-id: settlement-id }
            (merge settlement-data { status: "disputed" })
        )
        
        (ok true)
    )
)

;; Resolve dispute (platform operator only)
(define-public (resolve-dispute
    (settlement-id (string-ascii 64))
    (resolution (string-utf8 256))
    (new-status (string-ascii 20))
)
    (let
        (
            (dispute-data (unwrap! (get-dispute settlement-id) err-settlement-not-found))
            (settlement-data (unwrap! (get-settlement settlement-id) err-settlement-not-found))
        )
        ;; Only platform operator
        (asserts! (is-eq tx-sender (var-get platform-operator)) err-not-authorized)
        
        ;; Update dispute
        (map-set disputes
            { settlement-id: settlement-id }
            (merge dispute-data {
                resolved: true,
                resolution: (some resolution)
            })
        )
        
        ;; Update settlement status
        (map-set settlements
            { settlement-id: settlement-id }
            (merge settlement-data { status: new-status })
        )
        
        (ok true)
    )
)

;; Helper: Check rate limit
(define-private (check-rate-limit)
    (begin
        (if (is-eq stacks-block-height (var-get last-settlement-block))
            (begin
                (asserts! (< (var-get settlements-this-block) max-settlements-per-block) err-rate-limit-exceeded)
                (var-set settlements-this-block (+ (var-get settlements-this-block) u1))
            )
            (begin
                (var-set last-settlement-block stacks-block-height)
                (var-set settlements-this-block u1)
            )
        )
        (ok true)
    )
)

;; Helper: Fraud detection check
(define-private (fraud-check (user principal) (amount uint))
    (let
        (
            (block-window (/ stacks-block-height u100)) ;; 100-block windows
            (history (default-to 
                { claim-count: u0, total-claimed: u0 }
                (map-get? user-claim-history { user: user, block-window: block-window })
            ))
        )
        ;; Check for suspicious patterns (more than 50 claims in 100 blocks)
        (asserts! (< (get claim-count history) u50) err-fraud-detected)
        (ok true)
    )
)

;; Helper: Update claim history
(define-private (update-claim-history (user principal) (amount uint))
    (let
        (
            (block-window (/ stacks-block-height u100))
            (history (default-to 
                { claim-count: u0, total-claimed: u0 }
                (map-get? user-claim-history { user: user, block-window: block-window })
            ))
        )
        (map-set user-claim-history
            { user: user, block-window: block-window }
            {
                claim-count: (+ (get claim-count history) u1),
                total-claimed: (+ (get total-claimed history) amount)
            }
        )
    )
)

;; Update platform fee
(define-public (set-platform-fee (new-fee-bps uint))
    (begin
        (asserts! (is-eq tx-sender (var-get platform-operator)) err-not-authorized)
        (asserts! (<= new-fee-bps u1000) err-invalid-amount) ;; Max 10%
        (var-set platform-fee-bps new-fee-bps)
        (ok true)
    )
)

;; Enable/disable currency
(define-public (set-currency-support (currency (string-ascii 10)) (enabled bool) (min-amount uint))
    (begin
        (asserts! (is-eq tx-sender (var-get platform-operator)) err-not-authorized)
        (map-set supported-currencies { currency: currency } { enabled: enabled, min-amount: min-amount })
        (ok true)
    )
)

;; Update platform operator
(define-public (set-platform-operator (new-operator principal))
    (begin
        (asserts! (is-eq tx-sender (var-get platform-operator)) err-not-authorized)
        (var-set platform-operator new-operator)
        (ok true)
    )
)

;; title: settlements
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

