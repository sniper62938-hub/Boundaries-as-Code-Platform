;; title: policy-linter
;; version: 1.0.0
;; summary: Flags vague commitments and missing exit criteria in boundary policies
;; description: This contract validates policy declarations to ensure they have clear
;;              time constraints, measurable limits, exit criteria, and accountability

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-invalid-policy (err u101))
(define-constant err-policy-not-found (err u102))
(define-constant err-already-validated (err u103))
(define-constant err-title-too-short (err u104))
(define-constant err-description-too-short (err u105))
(define-constant err-missing-time-constraint (err u106))
(define-constant err-missing-exit-criteria (err u107))
(define-constant err-time-constraint-too-low (err u108))

;; Minimum requirements for policy validation
(define-constant min-title-length u5)
(define-constant min-description-length u20)
(define-constant min-time-hours u1)
(define-constant max-time-hours u8760) ;; 1 year in hours

;; data vars
(define-data-var policy-counter uint u0)
(define-data-var total-validated uint u0)
(define-data-var total-rejected uint u0)

;; data maps
(define-map policies
  uint
  {
    title: (string-ascii 100),
    description: (string-ascii 500),
    time-constraint: uint,
    energy-limit: uint,
    exit-criteria: (string-ascii 200),
    creator: principal,
    validated: bool,
    created-at: uint,
    validated-at: (optional uint),
    validation-issues: (list 10 (string-ascii 50))
  }
)

(define-map policy-issues
  uint
  (list 20 (string-ascii 100))
)

(define-map user-policies
  principal
  (list 100 uint)
)

;; private functions

(define-private (validate-title (title (string-ascii 100)))
  (>= (len title) min-title-length)
)

(define-private (validate-description (description (string-ascii 500)))
  (>= (len description) min-description-length)
)

(define-private (validate-time-constraint (hours uint))
  (and (>= hours min-time-hours) (<= hours max-time-hours))
)

(define-private (validate-exit-criteria (criteria (string-ascii 200)))
  (>= (len criteria) u10)
)

(define-private (check-policy-completeness
  (title (string-ascii 100))
  (description (string-ascii 500))
  (time-constraint uint)
  (exit-criteria (string-ascii 200))
  )
  (let
    (
      (title-valid (validate-title title))
      (desc-valid (validate-description description))
      (time-valid (validate-time-constraint time-constraint))
      (exit-valid (validate-exit-criteria exit-criteria))
    )
    (and title-valid desc-valid time-valid exit-valid)
  )
)

(define-private (add-policy-to-user (user principal) (policy-id uint))
  (let
    (
      (current-policies (default-to (list) (map-get? user-policies user)))
    )
    (map-set user-policies user (unwrap-panic (as-max-len? (append current-policies policy-id) u100)))
  )
)

;; public functions

(define-public (submit-policy
  (title (string-ascii 100))
  (description (string-ascii 500))
  (time-constraint uint)
  (energy-limit uint)
  (exit-criteria (string-ascii 200))
  )
  (let
    (
      (policy-id (+ (var-get policy-counter) u1))
      (is-valid (check-policy-completeness title description time-constraint exit-criteria))
      (current-block stacks-block-height)
    )
    ;; Basic validation checks
    (asserts! (validate-title title) err-title-too-short)
    (asserts! (validate-description description) err-description-too-short)
    (asserts! (validate-time-constraint time-constraint) err-missing-time-constraint)
    (asserts! (validate-exit-criteria exit-criteria) err-missing-exit-criteria)
    
    ;; Create policy
    (map-set policies policy-id
      {
        title: title,
        description: description,
        time-constraint: time-constraint,
        energy-limit: energy-limit,
        exit-criteria: exit-criteria,
        creator: tx-sender,
        validated: is-valid,
        created-at: current-block,
        validated-at: (if is-valid (some current-block) none),
        validation-issues: (list)
      }
    )
    
    ;; Update counters
    (var-set policy-counter policy-id)
    (if is-valid
      (var-set total-validated (+ (var-get total-validated) u1))
      (var-set total-rejected (+ (var-get total-rejected) u1))
    )
    
    ;; Add to user's policy list
    (add-policy-to-user tx-sender policy-id)
    
    (ok policy-id)
  )
)

(define-public (validate-policy (policy-id uint))
  (let
    (
      (policy (unwrap! (map-get? policies policy-id) err-policy-not-found))
      (current-block stacks-block-height)
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (not (get validated policy)) err-already-validated)
    
    (let
      (
        (is-valid (check-policy-completeness
          (get title policy)
          (get description policy)
          (get time-constraint policy)
          (get exit-criteria policy)
        ))
      )
      (map-set policies policy-id
        (merge policy {
          validated: is-valid,
          validated-at: (some current-block)
        })
      )
      
      (if is-valid
        (begin
          (var-set total-validated (+ (var-get total-validated) u1))
          (var-set total-rejected (- (var-get total-rejected) u1))
        )
        true
      )
      
      (ok is-valid)
    )
  )
)

(define-public (update-policy-status (policy-id uint) (validated bool))
  (let
    (
      (policy (unwrap! (map-get? policies policy-id) err-policy-not-found))
    )
    (asserts! (is-eq tx-sender (get creator policy)) err-owner-only)
    
    (map-set policies policy-id
      (merge policy { validated: validated })
    )
    (ok true)
  )
)

;; read only functions

(define-read-only (get-policy (policy-id uint))
  (ok (map-get? policies policy-id))
)

(define-read-only (get-policy-validation-status (policy-id uint))
  (ok (get validated (unwrap! (map-get? policies policy-id) err-policy-not-found)))
)

(define-read-only (get-user-policies (user principal))
  (ok (default-to (list) (map-get? user-policies user)))
)

(define-read-only (get-policy-count)
  (ok (var-get policy-counter))
)

(define-read-only (get-validation-stats)
  (ok {
    total-policies: (var-get policy-counter),
    validated: (var-get total-validated),
    rejected: (var-get total-rejected)
  })
)

(define-read-only (check-policy-validity
  (title (string-ascii 100))
  (description (string-ascii 500))
  (time-constraint uint)
  (exit-criteria (string-ascii 200))
  )
  (ok (check-policy-completeness title description time-constraint exit-criteria))
)

(define-read-only (get-policy-creator (policy-id uint))
  (ok (get creator (unwrap! (map-get? policies policy-id) err-policy-not-found)))
)

(define-read-only (get-policy-time-constraint (policy-id uint))
  (ok (get time-constraint (unwrap! (map-get? policies policy-id) err-policy-not-found)))
)

(define-read-only (get-policy-energy-limit (policy-id uint))
  (ok (get energy-limit (unwrap! (map-get? policies policy-id) err-policy-not-found)))
)

