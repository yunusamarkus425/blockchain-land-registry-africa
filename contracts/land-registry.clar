;; Blockchain Land Registry for Africa
;; Immutable land ownership titles recorded on Bitcoin to prevent fraud
;; This contract manages land parcel registration, ownership transfers, and dispute resolution

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-invalid-parcel (err u104))
(define-constant err-transfer-pending (err u105))
(define-constant err-no-transfer (err u106))
(define-constant err-not-seller (err u107))
(define-constant err-not-buyer (err u108))
(define-constant err-invalid-coordinates (err u109))
(define-constant err-invalid-area (err u110))
(define-constant err-dispute-exists (err u111))
(define-constant err-no-dispute (err u112))
(define-constant err-dispute-resolved (err u113))
(define-constant err-not-authority (err u114))
(define-constant err-already-authority (err u115))
(define-constant err-invalid-status (err u116))
(define-constant err-already-voted (err u117))
(define-constant err-cannot-self-transfer (err u118))

;; Minimum transfer waiting period (blocks)
(define-constant transfer-waiting-period u144) ;; Approximately 24 hours

;; Data Variables
(define-data-var parcel-counter uint u0)
(define-data-var dispute-counter uint u0)
(define-data-var transfer-counter uint u0)

;; Data Maps

;; Land parcel registry - core data structure
(define-map land-parcels
  { parcel-id: uint }
  {
    owner: principal,
    latitude: int,
    longitude: int,
    area-sqm: uint,
    registration-block: uint,
    jurisdiction: (string-ascii 100),
    parcel-number: (string-ascii 50),
    verified: bool,
    last-transfer-block: uint
  }
)

;; Ownership history tracking
(define-map ownership-history
  { parcel-id: uint, index: uint }
  {
    previous-owner: principal,
    new-owner: principal,
    transfer-block: uint,
    transfer-id: uint
  }
)

;; Track ownership history count per parcel
(define-map ownership-history-count
  { parcel-id: uint }
  { count: uint }
)

;; Pending transfer requests
(define-map transfer-requests
  { parcel-id: uint }
  {
    seller: principal,
    buyer: principal,
    initiated-block: uint,
    approved: bool,
    transfer-id: uint
  }
)

;; Dispute records
(define-map disputes
  { dispute-id: uint }
  {
    parcel-id: uint,
    claimant: principal,
    current-owner: principal,
    reason: (string-utf8 500),
    evidence-hash: (string-ascii 64),
    status: (string-ascii 20),
    opened-block: uint,
    resolved-block: uint,
    resolution: (string-utf8 500)
  }
)

;; Active disputes per parcel
(define-map parcel-disputes
  { parcel-id: uint }
  { dispute-id: uint, active: bool }
)

;; Land registry authorities
(define-map authorities
  { authority: principal }
  { active: bool, added-block: uint }
)

;; Dispute voting records
(define-map dispute-votes
  { dispute-id: uint, voter: principal }
  { vote: bool, voted-block: uint }
)

;; Dispute vote counts
(define-map dispute-vote-count
  { dispute-id: uint }
  { approve: uint, reject: uint }
)

;; Authority Management Functions

(define-public (initialize-authority (new-authority principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-none (map-get? authorities { authority: new-authority })) err-already-authority)
    (ok (map-set authorities 
      { authority: new-authority }
      { active: true, added-block: stacks-block-height }
    ))
  )
)

(define-public (add-authority (new-authority principal))
  (begin
    (asserts! (is-authority tx-sender) err-not-authority)
    (asserts! (is-none (map-get? authorities { authority: new-authority })) err-already-authority)
    (ok (map-set authorities 
      { authority: new-authority }
      { active: true, added-block: stacks-block-height }
    ))
  )
)

(define-public (remove-authority (old-authority principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set authorities 
      { authority: old-authority }
      { active: false, added-block: stacks-block-height }
    ))
  )
)

;; Land Parcel Registration Functions

(define-public (register-land-parcel
    (latitude int)
    (longitude int)
    (area-sqm uint)
    (jurisdiction (string-ascii 100))
    (parcel-number (string-ascii 50))
  )
  (let
    (
      (new-parcel-id (+ (var-get parcel-counter) u1))
    )
    (asserts! (is-authority tx-sender) err-not-authority)
    (asserts! (> area-sqm u0) err-invalid-area)
    (asserts! (and (>= latitude (* -90 1000000)) (<= latitude (* 90 1000000))) err-invalid-coordinates)
    (asserts! (and (>= longitude (* -180 1000000)) (<= longitude (* 180 1000000))) err-invalid-coordinates)
    
    (map-set land-parcels
      { parcel-id: new-parcel-id }
      {
        owner: tx-sender,
        latitude: latitude,
        longitude: longitude,
        area-sqm: area-sqm,
        registration-block: stacks-block-height,
        jurisdiction: jurisdiction,
        parcel-number: parcel-number,
        verified: true,
        last-transfer-block: stacks-block-height
      }
    )
    
    (map-set ownership-history-count
      { parcel-id: new-parcel-id }
      { count: u0 }
    )
    
    (var-set parcel-counter new-parcel-id)
    (ok new-parcel-id)
  )
)

(define-public (register-land-for-owner
    (owner principal)
    (latitude int)
    (longitude int)
    (area-sqm uint)
    (jurisdiction (string-ascii 100))
    (parcel-number (string-ascii 50))
  )
  (let
    (
      (new-parcel-id (+ (var-get parcel-counter) u1))
    )
    (asserts! (is-authority tx-sender) err-not-authority)
    (asserts! (> area-sqm u0) err-invalid-area)
    (asserts! (and (>= latitude (* -90 1000000)) (<= latitude (* 90 1000000))) err-invalid-coordinates)
    (asserts! (and (>= longitude (* -180 1000000)) (<= longitude (* 180 1000000))) err-invalid-coordinates)
    
    (map-set land-parcels
      { parcel-id: new-parcel-id }
      {
        owner: owner,
        latitude: latitude,
        longitude: longitude,
        area-sqm: area-sqm,
        registration-block: stacks-block-height,
        jurisdiction: jurisdiction,
        parcel-number: parcel-number,
        verified: true,
        last-transfer-block: stacks-block-height
      }
    )
    
    (map-set ownership-history-count
      { parcel-id: new-parcel-id }
      { count: u0 }
    )
    
    (var-set parcel-counter new-parcel-id)
    (ok new-parcel-id)
  )
)

;; Ownership Transfer Functions

(define-public (initiate-transfer (parcel-id uint) (buyer principal))
  (let
    (
      (parcel (unwrap! (map-get? land-parcels { parcel-id: parcel-id }) err-not-found))
      (new-transfer-id (+ (var-get transfer-counter) u1))
    )
    (asserts! (is-eq (get owner parcel) tx-sender) err-unauthorized)
    (asserts! (not (is-eq tx-sender buyer)) err-cannot-self-transfer)
    (asserts! (is-none (map-get? transfer-requests { parcel-id: parcel-id })) err-transfer-pending)
    
    (map-set transfer-requests
      { parcel-id: parcel-id }
      {
        seller: tx-sender,
        buyer: buyer,
        initiated-block: stacks-block-height,
        approved: false,
        transfer-id: new-transfer-id
      }
    )
    
    (var-set transfer-counter new-transfer-id)
    (ok true)
  )
)

(define-public (approve-transfer (parcel-id uint))
  (let
    (
      (transfer (unwrap! (map-get? transfer-requests { parcel-id: parcel-id }) err-no-transfer))
      (parcel (unwrap! (map-get? land-parcels { parcel-id: parcel-id }) err-not-found))
      (history-count (default-to { count: u0 } (map-get? ownership-history-count { parcel-id: parcel-id })))
      (new-count (+ (get count history-count) u1))
    )
    (asserts! (is-eq tx-sender (get buyer transfer)) err-not-buyer)
    (asserts! (>= stacks-block-height (+ (get initiated-block transfer) transfer-waiting-period)) err-transfer-pending)
    
    ;; Record ownership history
    (map-set ownership-history
      { parcel-id: parcel-id, index: new-count }
      {
        previous-owner: (get seller transfer),
        new-owner: (get buyer transfer),
        transfer-block: stacks-block-height,
        transfer-id: (get transfer-id transfer)
      }
    )
    
    ;; Update history count
    (map-set ownership-history-count
      { parcel-id: parcel-id }
      { count: new-count }
    )
    
    ;; Update parcel owner
    (map-set land-parcels
      { parcel-id: parcel-id }
      (merge parcel { 
        owner: (get buyer transfer),
        last-transfer-block: stacks-block-height
      })
    )
    
    ;; Remove transfer request
    (map-delete transfer-requests { parcel-id: parcel-id })
    
    (ok true)
  )
)

(define-public (cancel-transfer (parcel-id uint))
  (let
    (
      (transfer (unwrap! (map-get? transfer-requests { parcel-id: parcel-id }) err-no-transfer))
    )
    (asserts! (is-eq tx-sender (get seller transfer)) err-not-seller)
    (ok (map-delete transfer-requests { parcel-id: parcel-id }))
  )
)

;; Dispute Management Functions

(define-public (open-dispute
    (parcel-id uint)
    (reason (string-utf8 500))
    (evidence-hash (string-ascii 64))
  )
  (let
    (
      (parcel (unwrap! (map-get? land-parcels { parcel-id: parcel-id }) err-not-found))
      (existing-dispute (map-get? parcel-disputes { parcel-id: parcel-id }))
      (new-dispute-id (+ (var-get dispute-counter) u1))
    )
    (asserts! (or (is-none existing-dispute) (not (get active (unwrap! existing-dispute err-dispute-exists)))) err-dispute-exists)
    
    (map-set disputes
      { dispute-id: new-dispute-id }
      {
        parcel-id: parcel-id,
        claimant: tx-sender,
        current-owner: (get owner parcel),
        reason: reason,
        evidence-hash: evidence-hash,
        status: "open",
        opened-block: stacks-block-height,
        resolved-block: u0,
        resolution: u""
      }
    )
    
    (map-set parcel-disputes
      { parcel-id: parcel-id }
      { dispute-id: new-dispute-id, active: true }
    )
    
    (map-set dispute-vote-count
      { dispute-id: new-dispute-id }
      { approve: u0, reject: u0 }
    )
    
    (var-set dispute-counter new-dispute-id)
    (ok new-dispute-id)
  )
)

(define-public (submit-dispute-evidence
    (dispute-id uint)
    (evidence-hash (string-ascii 64))
  )
  (let
    (
      (dispute (unwrap! (map-get? disputes { dispute-id: dispute-id }) err-no-dispute))
    )
    (asserts! (is-eq tx-sender (get claimant dispute)) err-unauthorized)
    (asserts! (is-eq (get status dispute) "open") err-dispute-resolved)
    
    (ok (map-set disputes
      { dispute-id: dispute-id }
      (merge dispute { evidence-hash: evidence-hash })
    ))
  )
)

(define-public (vote-on-dispute (dispute-id uint) (approve bool))
  (let
    (
      (dispute (unwrap! (map-get? disputes { dispute-id: dispute-id }) err-no-dispute))
      (vote-counts (default-to { approve: u0, reject: u0 } (map-get? dispute-vote-count { dispute-id: dispute-id })))
    )
    (asserts! (is-authority tx-sender) err-not-authority)
    (asserts! (is-eq (get status dispute) "open") err-dispute-resolved)
    (asserts! (is-none (map-get? dispute-votes { dispute-id: dispute-id, voter: tx-sender })) err-already-voted)
    
    (map-set dispute-votes
      { dispute-id: dispute-id, voter: tx-sender }
      { vote: approve, voted-block: stacks-block-height }
    )
    
    (if approve
      (map-set dispute-vote-count
        { dispute-id: dispute-id }
        { approve: (+ (get approve vote-counts) u1), reject: (get reject vote-counts) }
      )
      (map-set dispute-vote-count
        { dispute-id: dispute-id }
        { approve: (get approve vote-counts), reject: (+ (get reject vote-counts) u1) }
      )
    )
    
    (ok true)
  )
)

(define-public (resolve-dispute
    (dispute-id uint)
    (approved bool)
    (resolution (string-utf8 500))
  )
  (let
    (
      (dispute (unwrap! (map-get? disputes { dispute-id: dispute-id }) err-no-dispute))
      (parcel (unwrap! (map-get? land-parcels { parcel-id: (get parcel-id dispute) }) err-not-found))
      (history-count (default-to { count: u0 } (map-get? ownership-history-count { parcel-id: (get parcel-id dispute) })))
      (new-count (+ (get count history-count) u1))
    )
    (asserts! (is-authority tx-sender) err-not-authority)
    (asserts! (is-eq (get status dispute) "open") err-dispute-resolved)
    
    (map-set disputes
      { dispute-id: dispute-id }
      (merge dispute {
        status: (if approved "approved" "rejected"),
        resolved-block: stacks-block-height,
        resolution: resolution
      })
    )
    
    (map-set parcel-disputes
      { parcel-id: (get parcel-id dispute) }
      { dispute-id: dispute-id, active: false }
    )
    
    ;; If dispute approved, transfer ownership to claimant
    (if approved
      (begin
        (map-set ownership-history
          { parcel-id: (get parcel-id dispute), index: new-count }
          {
            previous-owner: (get current-owner dispute),
            new-owner: (get claimant dispute),
            transfer-block: stacks-block-height,
            transfer-id: u0
          }
        )
        
        (map-set ownership-history-count
          { parcel-id: (get parcel-id dispute) }
          { count: new-count }
        )
        
        (map-set land-parcels
          { parcel-id: (get parcel-id dispute) }
          (merge parcel { 
            owner: (get claimant dispute),
            last-transfer-block: stacks-block-height
          })
        )
      )
      true
    )
    
    (ok approved)
  )
)

;; Read-only Functions

(define-read-only (get-parcel-info (parcel-id uint))
  (map-get? land-parcels { parcel-id: parcel-id })
)

(define-read-only (get-parcel-owner (parcel-id uint))
  (match (map-get? land-parcels { parcel-id: parcel-id })
    parcel (ok (get owner parcel))
    err-not-found
  )
)

(define-read-only (verify-ownership (parcel-id uint) (claimed-owner principal))
  (match (map-get? land-parcels { parcel-id: parcel-id })
    parcel (ok (is-eq (get owner parcel) claimed-owner))
    err-not-found
  )
)

(define-read-only (get-ownership-history (parcel-id uint) (index uint))
  (map-get? ownership-history { parcel-id: parcel-id, index: index })
)

(define-read-only (get-ownership-history-count (parcel-id uint))
  (default-to { count: u0 } (map-get? ownership-history-count { parcel-id: parcel-id }))
)

(define-read-only (get-transfer-request (parcel-id uint))
  (map-get? transfer-requests { parcel-id: parcel-id })
)

(define-read-only (get-dispute-info (dispute-id uint))
  (map-get? disputes { dispute-id: dispute-id })
)

(define-read-only (get-parcel-dispute (parcel-id uint))
  (map-get? parcel-disputes { parcel-id: parcel-id })
)

(define-read-only (is-authority (address principal))
  (match (map-get? authorities { authority: address })
    auth-info (get active auth-info)
    false
  )
)

(define-read-only (get-dispute-votes (dispute-id uint))
  (map-get? dispute-vote-count { dispute-id: dispute-id })
)

(define-read-only (has-voted (dispute-id uint) (voter principal))
  (is-some (map-get? dispute-votes { dispute-id: dispute-id, voter: voter }))
)

(define-read-only (get-total-parcels)
  (ok (var-get parcel-counter))
)

(define-read-only (get-total-disputes)
  (ok (var-get dispute-counter))
)

(define-read-only (get-total-transfers)
  (ok (var-get transfer-counter))
)

(define-read-only (get-contract-owner)
  (ok contract-owner)
)

;; title: land-registry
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

