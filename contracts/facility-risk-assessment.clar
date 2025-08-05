;; Public Facility Risk Assessment Contract
;; Identifies safety hazards and insurance risks in government buildings

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-UNAUTHORIZED (err u200))
(define-constant ERR-INVALID-INPUT (err u201))
(define-constant ERR-FACILITY-NOT-FOUND (err u202))
(define-constant ERR-ASSESSMENT-EXISTS (err u203))

;; Data Variables
(define-data-var next-facility-id uint u1)
(define-data-var next-assessment-id uint u1)

;; Data Maps
(define-map facilities
  { facility-id: uint }
  {
    name: (string-ascii 100),
    address: (string-ascii 200),
    facility-type: (string-ascii 50),
    built-year: uint,
    square-footage: uint,
    occupancy-limit: uint,
    active: bool
  }
)

(define-map risk-assessments
  { assessment-id: uint }
  {
    facility-id: uint,
    assessor: principal,
    risk-score: uint, ;; 1-100 scale
    hazards-identified: uint,
    inspection-date: uint,
    next-inspection: uint,
    critical-issues: uint,
    recommendations: (string-ascii 1000),
    status: (string-ascii 20)
  }
)

(define-map facility-current-risk
  { facility-id: uint }
  { current-risk-score: uint, last-assessment: uint }
)

(define-map authorized-assessors principal bool)

;; Authorization Functions
(define-public (add-assessor (assessor principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (ok (map-set authorized-assessors assessor true))
  )
)

(define-public (remove-assessor (assessor principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (ok (map-delete authorized-assessors assessor))
  )
)

;; Facility Management
(define-public (register-facility
  (name (string-ascii 100))
  (address (string-ascii 200))
  (facility-type (string-ascii 50))
  (built-year uint)
  (square-footage uint)
  (occupancy-limit uint)
)
  (let
    (
      (facility-id (var-get next-facility-id))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (asserts! (> built-year u1800) ERR-INVALID-INPUT)
    (asserts! (> square-footage u0) ERR-INVALID-INPUT)
    (asserts! (> occupancy-limit u0) ERR-INVALID-INPUT)

    (map-set facilities
      { facility-id: facility-id }
      {
        name: name,
        address: address,
        facility-type: facility-type,
        built-year: built-year,
        square-footage: square-footage,
        occupancy-limit: occupancy-limit,
        active: true
      }
    )
    (var-set next-facility-id (+ facility-id u1))
    (ok facility-id)
  )
)

;; Risk Assessment
(define-public (conduct-assessment
  (facility-id uint)
  (risk-score uint)
  (hazards-identified uint)
  (critical-issues uint)
  (recommendations (string-ascii 1000))
)
  (let
    (
      (assessment-id (var-get next-assessment-id))
      (facility (map-get? facilities { facility-id: facility-id }))
      (assessor-authorized (default-to false (map-get? authorized-assessors tx-sender)))
    )
    (asserts! (or (is-eq tx-sender CONTRACT-OWNER) assessor-authorized) ERR-UNAUTHORIZED)
    (asserts! (is-some facility) ERR-FACILITY-NOT-FOUND)
    (asserts! (and (>= risk-score u1) (<= risk-score u100)) ERR-INVALID-INPUT)

    (map-set risk-assessments
      { assessment-id: assessment-id }
      {
        facility-id: facility-id,
        assessor: tx-sender,
        risk-score: risk-score,
        hazards-identified: hazards-identified,
        inspection-date: block-height,
        next-inspection: (+ block-height u8760), ;; ~6 months
        critical-issues: critical-issues,
        recommendations: recommendations,
        status: "completed"
      }
    )

    (map-set facility-current-risk
      { facility-id: facility-id }
      { current-risk-score: risk-score, last-assessment: block-height }
    )

    (var-set next-assessment-id (+ assessment-id u1))
    (ok assessment-id)
  )
)

;; Update Facility Status
(define-public (update-facility-status (facility-id uint) (active bool))
  (let
    (
      (facility (map-get? facilities { facility-id: facility-id }))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (asserts! (is-some facility) ERR-FACILITY-NOT-FOUND)

    (ok (map-set facilities
      { facility-id: facility-id }
      (merge (unwrap-panic facility) { active: active })
    ))
  )
)

;; Read-only Functions
(define-read-only (get-facility (facility-id uint))
  (map-get? facilities { facility-id: facility-id })
)

(define-read-only (get-assessment (assessment-id uint))
  (map-get? risk-assessments { assessment-id: assessment-id })
)

(define-read-only (get-facility-current-risk (facility-id uint))
  (map-get? facility-current-risk { facility-id: facility-id })
)

(define-read-only (is-assessor (assessor principal))
  (default-to false (map-get? authorized-assessors assessor))
)

(define-read-only (calculate-insurance-multiplier (risk-score uint))
  (if (<= risk-score u20)
    u80  ;; Low risk: 0.8x multiplier
    (if (<= risk-score u50)
      u100 ;; Medium risk: 1.0x multiplier
      (if (<= risk-score u80)
        u150 ;; High risk: 1.5x multiplier
        u200 ;; Critical risk: 2.0x multiplier
      )
    )
  )
)

(define-read-only (needs-inspection (facility-id uint))
  (match (map-get? risk-assessments { assessment-id: facility-id })
    assessment (>= block-height (get next-inspection assessment))
    true ;; No assessment exists, needs inspection
  )
)
