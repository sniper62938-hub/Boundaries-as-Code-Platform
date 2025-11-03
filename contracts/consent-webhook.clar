;; title: consent-webhook
;; version: 1.0.0
;; summary: Requires explicit ACK before scope expands
;; description: This contract enforces consent protocols for any changes to established
;;              boundaries or policies, maintaining an audit trail of all consents

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-consent-not-found (err u201))
(define-constant err-already-acknowledged (err u202))
(define-constant err-already-rejected (err u203))
(define-constant err-not-authorized (err u204))
(define-constant err-expired-request (err u205))
(define-constant err-invalid-policy (err u206))
(define-constant err-pending-consent (err u207))
(define-constant err-description-too-short (err u208))

;; Consent request expiration (in blocks, ~24 hours)
(define-constant consent-expiration-blocks u144)
(define-constant min-description-length u10)

;; data vars
(define-data-var consent-counter uint u0)
(define-data-var total-acknowledged uint u0)
(define-data-var total-rejected uint u0)
(define-data-var total-expired uint u0)

;; Consent status types
(define-constant status-pending u0)
(define-constant status-acknowledged u1)
(define-constant status-rejected u2)
(define-constant status-expired u3)

;; data maps
(define-map consent-requests
  uint
  {
    policy-id: uint,
    requester: principal,
    target: principal,
    scope-change: (string-ascii 500),
    justification: (string-ascii 500),
    status: uint,
    created-at: uint,
    responded-at: (optional uint),
    expires-at: uint
  }
)

(define-map policy-consents
  uint
  (list 50 uint)
)

(define-map user-consent-requests
  principal
  (list 100 uint)
)

(define-map user-received-requests
  principal
  (list 100 uint)
)

;; private functions

(define-private (is-expired (expires-at uint))
  (>= stacks-block-height expires-at)
)

(define-private (add-consent-to-policy (policy-id uint) (consent-id uint))
  (let
    (
      (current-consents (default-to (list) (map-get? policy-consents policy-id)))
    )
    (map-set policy-consents policy-id 
      (unwrap-panic (as-max-len? (append current-consents consent-id) u50))
    )
  )
)

(define-private (add-consent-to-user (user principal) (consent-id uint))
  (let
    (
      (current-requests (default-to (list) (map-get? user-consent-requests user)))
    )
    (map-set user-consent-requests user 
      (unwrap-panic (as-max-len? (append current-requests consent-id) u100))
    )
  )
)

(define-private (add-received-to-user (user principal) (consent-id uint))
  (let
    (
      (current-received (default-to (list) (map-get? user-received-requests user)))
    )
    (map-set user-received-requests user 
      (unwrap-panic (as-max-len? (append current-received consent-id) u100))
    )
  )
)

;; public functions

(define-public (request-consent
  (policy-id uint)
  (target principal)
  (scope-change (string-ascii 500))
  (justification (string-ascii 500))
  )
  (let
    (
      (consent-id (+ (var-get consent-counter) u1))
      (current-block stacks-block-height)
      (expires-at (+ current-block consent-expiration-blocks))
    )
    ;; Validate inputs
    (asserts! (>= (len scope-change) min-description-length) err-description-too-short)
    (asserts! (>= (len justification) min-description-length) err-description-too-short)
    (asserts! (not (is-eq tx-sender target)) err-not-authorized)
    
    ;; Create consent request
    (map-set consent-requests consent-id
      {
        policy-id: policy-id,
        requester: tx-sender,
        target: target,
        scope-change: scope-change,
        justification: justification,
        status: status-pending,
        created-at: current-block,
        responded-at: none,
        expires-at: expires-at
      }
    )
    
    ;; Update mappings
    (var-set consent-counter consent-id)
    (add-consent-to-policy policy-id consent-id)
    (add-consent-to-user tx-sender consent-id)
    (add-received-to-user target consent-id)
    
    (ok consent-id)
  )
)

(define-public (acknowledge-consent (consent-id uint))
  (let
    (
      (consent (unwrap! (map-get? consent-requests consent-id) err-consent-not-found))
      (current-block stacks-block-height)
    )
    ;; Validate authorization
    (asserts! (is-eq tx-sender (get target consent)) err-not-authorized)
    (asserts! (is-eq (get status consent) status-pending) err-already-acknowledged)
    (asserts! (not (is-expired (get expires-at consent))) err-expired-request)
    
    ;; Update consent status
    (map-set consent-requests consent-id
      (merge consent {
        status: status-acknowledged,
        responded-at: (some current-block)
      })
    )
    
    ;; Update stats
    (var-set total-acknowledged (+ (var-get total-acknowledged) u1))
    
    (ok true)
  )
)

(define-public (reject-consent (consent-id uint) (reason (string-ascii 200)))
  (let
    (
      (consent (unwrap! (map-get? consent-requests consent-id) err-consent-not-found))
      (current-block stacks-block-height)
    )
    ;; Validate authorization
    (asserts! (is-eq tx-sender (get target consent)) err-not-authorized)
    (asserts! (is-eq (get status consent) status-pending) err-already-rejected)
    (asserts! (not (is-expired (get expires-at consent))) err-expired-request)
    
    ;; Update consent status
    (map-set consent-requests consent-id
      (merge consent {
        status: status-rejected,
        responded-at: (some current-block)
      })
    )
    
    ;; Update stats
    (var-set total-rejected (+ (var-get total-rejected) u1))
    
    (ok true)
  )
)

(define-public (mark-expired (consent-id uint))
  (let
    (
      (consent (unwrap! (map-get? consent-requests consent-id) err-consent-not-found))
    )
    ;; Validate expiration
    (asserts! (is-eq (get status consent) status-pending) err-already-acknowledged)
    (asserts! (is-expired (get expires-at consent)) err-not-authorized)
    
    ;; Update consent status
    (map-set consent-requests consent-id
      (merge consent {
        status: status-expired,
        responded-at: (some stacks-block-height)
      })
    )
    
    ;; Update stats
    (var-set total-expired (+ (var-get total-expired) u1))
    
    (ok true)
  )
)

(define-public (revoke-consent (consent-id uint))
  (let
    (
      (consent (unwrap! (map-get? consent-requests consent-id) err-consent-not-found))
    )
    ;; Only requester can revoke
    (asserts! (is-eq tx-sender (get requester consent)) err-not-authorized)
    (asserts! (is-eq (get status consent) status-pending) err-already-acknowledged)
    
    ;; Update consent status to rejected
    (map-set consent-requests consent-id
      (merge consent {
        status: status-rejected,
        responded-at: (some stacks-block-height)
      })
    )
    
    (ok true)
  )
)

;; read only functions

(define-read-only (get-consent-request (consent-id uint))
  (ok (map-get? consent-requests consent-id))
)

(define-read-only (get-consent-status (consent-id uint))
  (ok (get status (unwrap! (map-get? consent-requests consent-id) err-consent-not-found)))
)

(define-read-only (get-policy-consents (policy-id uint))
  (ok (default-to (list) (map-get? policy-consents policy-id)))
)

(define-read-only (get-user-requests (user principal))
  (ok (default-to (list) (map-get? user-consent-requests user)))
)

(define-read-only (get-user-received-requests (user principal))
  (ok (default-to (list) (map-get? user-received-requests user)))
)

(define-read-only (get-consent-stats)
  (ok {
    total-requests: (var-get consent-counter),
    acknowledged: (var-get total-acknowledged),
    rejected: (var-get total-rejected),
    expired: (var-get total-expired)
  })
)

(define-read-only (is-consent-expired (consent-id uint))
  (let
    (
      (consent (unwrap! (map-get? consent-requests consent-id) err-consent-not-found))
    )
    (ok (is-expired (get expires-at consent)))
  )
)

(define-read-only (get-consent-requester (consent-id uint))
  (ok (get requester (unwrap! (map-get? consent-requests consent-id) err-consent-not-found)))
)

(define-read-only (get-consent-target (consent-id uint))
  (ok (get target (unwrap! (map-get? consent-requests consent-id) err-consent-not-found)))
)

(define-read-only (can-acknowledge (consent-id uint) (user principal))
  (let
    (
      (consent (unwrap! (map-get? consent-requests consent-id) err-consent-not-found))
    )
    (ok (and 
      (is-eq user (get target consent))
      (is-eq (get status consent) status-pending)
      (not (is-expired (get expires-at consent)))
    ))
  )
)

