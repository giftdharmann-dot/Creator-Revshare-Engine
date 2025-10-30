;; Attribution Graph Contract
;; Tracks content lineage, remix detection, and attribution weight calculation

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-not-authorized (err u100))
(define-constant err-content-not-found (err u101))
(define-constant err-invalid-parent (err u102))
(define-constant err-circular-dependency (err u103))
(define-constant err-duplicate-content (err u104))
(define-constant err-invalid-weight (err u105))
(define-constant err-max-depth-exceeded (err u106))

;; Maximum chain depth to prevent infinite loops
(define-constant max-chain-depth u20)

;; Data Variables
(define-data-var platform-operator principal contract-owner)
(define-data-var total-content-count uint u0)
(define-data-var min-similarity-threshold uint u20) ;; Minimum 20% similarity to be considered derivative

;; Content Record Structure
(define-map content-registry
    { content-id: (string-ascii 64) }
    {
        creator: principal,
        parent-id: (optional (string-ascii 64)),
        metadata-uri: (string-utf8 256),
        created-at: uint,
        version: uint,
        similarity-score: uint, ;; 0-100, how much of parent content is retained
        is-original: bool,
        total-derivatives: uint,
        status: (string-ascii 20) ;; "active", "disputed", "removed"
    }
)

;; Attribution weights - tracks contribution percentages
(define-map attribution-weights
    { content-id: (string-ascii 64), contributor: principal }
    { weight: uint } ;; Percentage as uint (0-10000, representing 0.00%-100.00%)
)

;; Content relationships - parent to children mapping
(define-map content-children
    { parent-id: (string-ascii 64), child-id: (string-ascii 64) }
    { relationship-type: (string-ascii 20) } ;; "remix", "cover", "derivative", "sample"
)

;; Content versions - track evolution
(define-map content-versions
    { content-id: (string-ascii 64), version: uint }
    {
        updated-at: uint,
        change-description: (string-utf8 256),
        previous-metadata-uri: (string-utf8 256)
    }
)

;; Remix chain cache for efficient lookups
(define-map remix-chain-cache
    { content-id: (string-ascii 64) }
    { chain-depth: uint, root-content-id: (string-ascii 64) }
)

;; Read-only functions

;; Get content details
(define-read-only (get-content (content-id (string-ascii 64)))
    (map-get? content-registry { content-id: content-id })
)

;; Get attribution weight for a contributor
(define-read-only (get-attribution-weight (content-id (string-ascii 64)) (contributor principal))
    (default-to { weight: u0 }
        (map-get? attribution-weights { content-id: content-id, contributor: contributor })
    )
)

;; Get content relationship
(define-read-only (get-content-relationship (parent-id (string-ascii 64)) (child-id (string-ascii 64)))
    (map-get? content-children { parent-id: parent-id, child-id: child-id })
)

;; Get remix chain depth
(define-read-only (get-chain-depth (content-id (string-ascii 64)))
    (match (map-get? remix-chain-cache { content-id: content-id })
        cache (ok (get chain-depth cache))
        (ok u0)
    )
)

;; Get root content of chain
(define-read-only (get-root-content (content-id (string-ascii 64)))
    (match (map-get? remix-chain-cache { content-id: content-id })
        cache (ok (get root-content-id cache))
        (ok content-id)
    )
)

;; Check if content exists
(define-read-only (content-exists (content-id (string-ascii 64)))
    (is-some (map-get? content-registry { content-id: content-id }))
)

;; Get platform operator
(define-read-only (get-platform-operator)
    (ok (var-get platform-operator))
)

;; Get total content count
(define-read-only (get-total-content-count)
    (ok (var-get total-content-count))
)

;; Public functions

;; Register new content
(define-public (register-content 
    (content-id (string-ascii 64))
    (metadata-uri (string-utf8 256))
    (parent-id (optional (string-ascii 64)))
    (similarity-score uint)
    (relationship-type (string-ascii 20))
)
    (let
        (
            (is-original (is-none parent-id))
            (caller tx-sender)
        )
        ;; Validations
        (asserts! (not (content-exists content-id)) err-duplicate-content)
        (asserts! (<= similarity-score u100) err-invalid-weight)
        
        ;; Validate parent exists if provided
        (match parent-id
            parent-content-id
                (begin
                    (asserts! (content-exists parent-content-id) err-invalid-parent)
                    (asserts! (>= similarity-score (var-get min-similarity-threshold)) err-invalid-weight)
                    ;; Check chain depth
                    (let ((parent-depth (unwrap! (get-chain-depth parent-content-id) err-invalid-parent)))
                        (asserts! (< parent-depth max-chain-depth) err-max-depth-exceeded)
                        ;; Register child relationship
                        (map-set content-children
                            { parent-id: parent-content-id, child-id: content-id }
                            { relationship-type: relationship-type }
                        )
                        ;; Update parent's derivative count
                        (match (get-content parent-content-id)
                            parent-content
                                (map-set content-registry
                                    { content-id: parent-content-id }
                                    (merge parent-content { total-derivatives: (+ (get total-derivatives parent-content) u1) })
                                )
                            false
                        )
                        ;; Cache chain information
                        (let ((root-id (unwrap! (get-root-content parent-content-id) err-invalid-parent)))
                            (map-set remix-chain-cache
                                { content-id: content-id }
                                { chain-depth: (+ parent-depth u1), root-content-id: root-id }
                            )
                        )
                    )
                )
            ;; Original content
            (map-set remix-chain-cache
                { content-id: content-id }
                { chain-depth: u0, root-content-id: content-id }
            )
        )
        
        ;; Register content
        (map-set content-registry
            { content-id: content-id }
            {
                creator: caller,
                parent-id: parent-id,
                metadata-uri: metadata-uri,
                created-at: stacks-block-height,
                version: u1,
                similarity-score: similarity-score,
                is-original: is-original,
                total-derivatives: u0,
                status: "active"
            }
        )
        
        ;; Set initial attribution weight
        (map-set attribution-weights
            { content-id: content-id, contributor: caller }
            { weight: u10000 } ;; 100.00%
        )
        
        ;; If has parent, calculate and set attribution weights for ancestors
        (match parent-id
            parent-content-id
                (unwrap! (calculate-attribution-chain content-id parent-content-id similarity-score) err-invalid-parent)
            true
        )
        
        ;; Increment counter
        (var-set total-content-count (+ (var-get total-content-count) u1))
        
        (ok content-id)
    )
)

;; Calculate attribution weights through the chain
(define-private (calculate-attribution-chain 
    (content-id (string-ascii 64))
    (parent-id (string-ascii 64))
    (similarity-score uint)
)
    (let
        (
            (creator-weight (- u10000 (/ (* similarity-score u100) u1))) ;; Creator gets remaining %
            (parent-weight (/ (* similarity-score u100) u1)) ;; Parent gets similarity %
        )
        ;; Update creator's weight
        (map-set attribution-weights
            { content-id: content-id, contributor: tx-sender }
            { weight: creator-weight }
        )
        
        ;; Set parent's attribution
        (match (get-content parent-id)
            parent-content
                (begin
                    (map-set attribution-weights
                        { content-id: content-id, contributor: (get creator parent-content) }
                        { weight: parent-weight }
                    )
                    ;; If parent has a parent, recursively attribute
                    (match (get parent-id parent-content)
                        grandparent-id
                            (calculate-grandparent-attribution content-id grandparent-id parent-weight)
                        (ok true)
                    )
                )
            (ok true)
        )
    )
)

;; Helper to calculate grandparent attribution (simplified for depth=2)
(define-private (calculate-grandparent-attribution
    (content-id (string-ascii 64))
    (grandparent-id (string-ascii 64))
    (parent-weight uint)
)
    (match (get-content grandparent-id)
        grandparent-content
            (begin
                ;; Grandparent gets 50% of parent's weight as simplified model
                (map-set attribution-weights
                    { content-id: content-id, contributor: (get creator grandparent-content) }
                    { weight: (/ parent-weight u2) }
                )
                (ok true)
            )
        (ok false)
    )
)

;; Update content metadata (version bump)
(define-public (update-content-metadata
    (content-id (string-ascii 64))
    (new-metadata-uri (string-utf8 256))
    (change-description (string-utf8 256))
)
    (let
        (
            (content-data (unwrap! (get-content content-id) err-content-not-found))
        )
        ;; Only creator can update
        (asserts! (is-eq tx-sender (get creator content-data)) err-not-authorized)
        (asserts! (is-eq (get status content-data) "active") err-not-authorized)
        
        ;; Store version history
        (map-set content-versions
            { content-id: content-id, version: (get version content-data) }
            {
                updated-at: stacks-block-height,
                change-description: change-description,
                previous-metadata-uri: (get metadata-uri content-data)
            }
        )
        
        ;; Update content with new version
        (map-set content-registry
            { content-id: content-id }
            (merge content-data {
                metadata-uri: new-metadata-uri,
                version: (+ (get version content-data) u1)
            })
        )
        
        (ok true)
    )
)

;; Update content status (for dispute resolution)
(define-public (update-content-status
    (content-id (string-ascii 64))
    (new-status (string-ascii 20))
)
    (let
        (
            (content-data (unwrap! (get-content content-id) err-content-not-found))
        )
        ;; Only platform operator can update status
        (asserts! (is-eq tx-sender (var-get platform-operator)) err-not-authorized)
        
        (map-set content-registry
            { content-id: content-id }
            (merge content-data { status: new-status })
        )
        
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

;; Update minimum similarity threshold
(define-public (set-min-similarity-threshold (new-threshold uint))
    (begin
        (asserts! (is-eq tx-sender (var-get platform-operator)) err-not-authorized)
        (asserts! (<= new-threshold u100) err-invalid-weight)
        (var-set min-similarity-threshold new-threshold)
        (ok true)
    )
)

;; title: attribution-graph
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

