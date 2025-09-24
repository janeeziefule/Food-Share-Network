;; Decentralized Food Sharing Network Smart Contract
;; This contract facilitates the coordination of surplus food distribution
;; between food providers (restaurants, grocery stores, etc.) and recipients
;; (food banks, shelters, individuals in need)

;; Contract owner - deployer of the contract
(define-constant CONTRACT-OWNER tx-sender)

;; Error constants
(define-constant ERR-UNAUTHORIZED-ACCESS (err u100))
(define-constant ERR-INVALID-FOOD-ID (err u101))
(define-constant ERR-FOOD-NOT-AVAILABLE (err u102))
(define-constant ERR-ALREADY-CLAIMED (err u103))
(define-constant ERR-EXPIRED-FOOD (err u104))
(define-constant ERR-INVALID-QUANTITY (err u105))
(define-constant ERR-INSUFFICIENT-REPUTATION (err u106))
(define-constant ERR-SELF-CLAIM-NOT-ALLOWED (err u107))
(define-constant ERR-INVALID-EXPIRY-TIME (err u108))
(define-constant ERR-EMPTY-DESCRIPTION (err u109))
(define-constant ERR-INVALID-LOCATION (err u110))
(define-constant ERR-INVALID-PROVIDER (err u111))

;; Food status constants
(define-constant FOOD-STATUS-AVAILABLE u1)
(define-constant FOOD-STATUS-CLAIMED u2)
(define-constant FOOD-STATUS-DISTRIBUTED u3)
(define-constant FOOD-STATUS-EXPIRED u4)

;; Minimum reputation score required to claim food
(define-constant MIN-REPUTATION-SCORE u50)

;; Maximum description length
(define-constant MAX-DESCRIPTION-LENGTH u500)

;; Global variables
(define-data-var next-food-id uint u1)
(define-data-var total-food-distributed uint u0)

;; Data maps
;; Stores food listing information
(define-map food-listings uint {
    provider: principal,
    description: (string-ascii 500),
    quantity: uint,
    expiry-block: uint,
    location: (string-ascii 200),
    status: uint,
    created-block: uint
})

;; Stores food claims information
(define-map food-claims uint {
    recipient: principal,
    claimed-block: uint,
    distributed-block: (optional uint)
})

;; User reputation system
(define-map user-reputation principal {
    score: uint,
    total-provided: uint,
    total-claimed: uint,
    total-distributed: uint
})

;; Provider verification status
(define-map verified-providers principal bool)

;; Helper functions
;; Validates if a string is not empty
(define-private (is-valid-description (description (string-ascii 500)))
    (> (len description) u0))

;; Validates location string
(define-private (is-valid-location (location (string-ascii 200)))
    (> (len location) u0))

;; Validates if a principal is valid (not null/empty)
(define-private (is-valid-principal (user principal))
    (not (is-eq user 'SP000000000000000000002Q6VF78)))

;; Checks if food item exists
(define-private (food-exists (food-id uint))
    (is-some (map-get? food-listings food-id)))

;; Gets current reputation score for a user
(define-private (get-reputation-score (user principal))
    (default-to u100 (get score (map-get? user-reputation user))))

;; Updates user reputation
(define-private (update-user-reputation (user principal) (score-change int))
    (let ((current-rep (default-to {score: u100, total-provided: u0, total-claimed: u0, total-distributed: u0}
                                  (map-get? user-reputation user))))
        (map-set user-reputation user 
            (merge current-rep {score: (if (>= score-change 0)
                                        (+ (get score current-rep) (to-uint score-change))
                                        (if (> (get score current-rep) (to-uint (- 0 score-change)))
                                            (- (get score current-rep) (to-uint (- 0 score-change)))
                                            u0))}))))

;; Public functions
;; Allows verified providers to list surplus food
(define-public (list-food (description (string-ascii 500)) 
                         (quantity uint) 
                         (expiry-blocks uint) 
                         (location (string-ascii 200)))
    (let ((food-id (var-get next-food-id))
          (expiry-block (+ block-height expiry-blocks)))
        ;; Validate inputs
        (asserts! (is-valid-description description) ERR-EMPTY-DESCRIPTION)
        (asserts! (> quantity u0) ERR-INVALID-QUANTITY)
        (asserts! (> expiry-blocks u0) ERR-INVALID-EXPIRY-TIME)
        (asserts! (is-valid-location location) ERR-INVALID-LOCATION)
        
        ;; Store food listing
        (map-set food-listings food-id {
            provider: tx-sender,
            description: description,
            quantity: quantity,
            expiry-block: expiry-block,
            location: location,
            status: FOOD-STATUS-AVAILABLE,
            created-block: block-height
        })
        
        ;; Update provider statistics
        (let ((current-rep (default-to {score: u100, total-provided: u0, total-claimed: u0, total-distributed: u0}
                                      (map-get? user-reputation tx-sender))))
            (map-set user-reputation tx-sender 
                (merge current-rep {total-provided: (+ (get total-provided current-rep) u1)})))
        
        ;; Increment food ID counter
        (var-set next-food-id (+ food-id u1))
        
        ;; Return success with food ID
        (ok food-id)))

;; Allows users to claim available food
(define-public (claim-food (food-id uint))
    (let ((food-listing (unwrap! (map-get? food-listings food-id) ERR-INVALID-FOOD-ID)))
        ;; Validate claim conditions
        (asserts! (is-eq (get status food-listing) FOOD-STATUS-AVAILABLE) ERR-FOOD-NOT-AVAILABLE)
        (asserts! (<= block-height (get expiry-block food-listing)) ERR-EXPIRED-FOOD)
        (asserts! (not (is-eq tx-sender (get provider food-listing))) ERR-SELF-CLAIM-NOT-ALLOWED)
        (asserts! (>= (get-reputation-score tx-sender) MIN-REPUTATION-SCORE) ERR-INSUFFICIENT-REPUTATION)
        (asserts! (is-none (map-get? food-claims food-id)) ERR-ALREADY-CLAIMED)
        
        ;; Update food status to claimed
        (map-set food-listings food-id (merge food-listing {status: FOOD-STATUS-CLAIMED}))
        
        ;; Record the claim
        (map-set food-claims food-id {
            recipient: tx-sender,
            claimed-block: block-height,
            distributed-block: none
        })
        
        ;; Update recipient statistics
        (let ((current-rep (default-to {score: u100, total-provided: u0, total-claimed: u0, total-distributed: u0}
                                      (map-get? user-reputation tx-sender))))
            (map-set user-reputation tx-sender 
                (merge current-rep {total-claimed: (+ (get total-claimed current-rep) u1)})))
        
        (ok true)))

;; Confirms food distribution (called by provider after successful handoff)
(define-public (confirm-distribution (food-id uint))
    (let ((food-listing (unwrap! (map-get? food-listings food-id) ERR-INVALID-FOOD-ID))
          (food-claim (unwrap! (map-get? food-claims food-id) ERR-FOOD-NOT-AVAILABLE)))
        ;; Only the provider can confirm distribution
        (asserts! (is-eq tx-sender (get provider food-listing)) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (is-eq (get status food-listing) FOOD-STATUS-CLAIMED) ERR-FOOD-NOT-AVAILABLE)
        
        ;; Update food status to distributed
        (map-set food-listings food-id (merge food-listing {status: FOOD-STATUS-DISTRIBUTED}))
        
        ;; Update claim with distribution timestamp
        (map-set food-claims food-id (merge food-claim {distributed-block: (some block-height)}))
        
        ;; Update global counter
        (var-set total-food-distributed (+ (var-get total-food-distributed) u1))
        
        ;; Increase reputation for both provider and recipient
        (update-user-reputation (get provider food-listing) 10)
        (update-user-reputation (get recipient food-claim) 5)
        
        ;; Update distribution statistics
        (let ((provider-rep (default-to {score: u100, total-provided: u0, total-claimed: u0, total-distributed: u0}
                                       (map-get? user-reputation (get provider food-listing))))
              (recipient-rep (default-to {score: u100, total-provided: u0, total-claimed: u0, total-distributed: u0}
                                        (map-get? user-reputation (get recipient food-claim)))))
            (map-set user-reputation (get provider food-listing)
                (merge provider-rep {total-distributed: (+ (get total-distributed provider-rep) u1)}))
            (map-set user-reputation (get recipient food-claim)
                (merge recipient-rep {total-distributed: (+ (get total-distributed recipient-rep) u1)})))
        
        (ok true)))

;; Marks expired food as no longer available
(define-public (mark-expired (food-id uint))
    (let ((food-listing (unwrap! (map-get? food-listings food-id) ERR-INVALID-FOOD-ID)))
        ;; Check if food is actually expired
        (asserts! (> block-height (get expiry-block food-listing)) ERR-FOOD-NOT-AVAILABLE)
        (asserts! (is-eq (get status food-listing) FOOD-STATUS-AVAILABLE) ERR-FOOD-NOT-AVAILABLE)
        
        ;; Update status to expired
        (map-set food-listings food-id (merge food-listing {status: FOOD-STATUS-EXPIRED}))
        
        ;; Slightly decrease provider reputation for expired food
        (update-user-reputation (get provider food-listing) -2)
        
        (ok true)))

;; Admin function to verify providers
(define-public (verify-provider (provider principal))
    (begin
        ;; Validate access and input
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (is-valid-principal provider) ERR-INVALID-PROVIDER)
        (asserts! (not (is-eq provider CONTRACT-OWNER)) ERR-INVALID-PROVIDER)
        
        ;; Set provider verification
        (map-set verified-providers provider true)
        (ok true)))

;; Admin function to remove provider verification
(define-public (remove-provider-verification (provider principal))
    (begin
        ;; Validate access and input
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (is-valid-principal provider) ERR-INVALID-PROVIDER)
        
        ;; Remove provider verification
        (map-delete verified-providers provider)
        (ok true)))

;; Read-only functions
;; Get food listing details
(define-read-only (get-food-listing (food-id uint))
    (map-get? food-listings food-id))

;; Get food claim details
(define-read-only (get-food-claim (food-id uint))
    (map-get? food-claims food-id))

;; Get user reputation
(define-read-only (get-user-reputation (user principal))
    (default-to {score: u100, total-provided: u0, total-claimed: u0, total-distributed: u0}
                (map-get? user-reputation user)))

;; Check if provider is verified
(define-read-only (is-provider-verified (provider principal))
    (default-to false (map-get? verified-providers provider)))

;; Get total food distributed
(define-read-only (get-total-food-distributed)
    (var-get total-food-distributed))

;; Get next food ID
(define-read-only (get-next-food-id)
    (var-get next-food-id))

;; Get contract owner
(define-read-only (get-contract-owner)
    CONTRACT-OWNER)

;; Check if food is available for claiming
(define-read-only (is-food-available (food-id uint))
    (match (map-get? food-listings food-id)
        food-listing (and (is-eq (get status food-listing) FOOD-STATUS-AVAILABLE)
                         (<= block-height (get expiry-block food-listing)))
        false))

;; Get food status
(define-read-only (get-food-status (food-id uint))
    (match (map-get? food-listings food-id)
        food-listing (some (get status food-listing))
        none))