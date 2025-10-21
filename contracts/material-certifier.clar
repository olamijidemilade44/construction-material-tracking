
;; Material Certifier Contract for Construction Material Tracking
;; Certifies construction materials and quality standards

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-UNAUTHORIZED (err u100))
(define-constant ERR-MATERIAL-NOT-FOUND (err u101))
(define-constant ERR-INVALID-MATERIAL-DATA (err u102))
(define-constant ERR-MATERIAL-ALREADY-EXISTS (err u103))
(define-constant ERR-INVALID-RATING (err u104))
(define-constant ERR-CERTIFICATE-NOT-FOUND (err u105))
(define-constant ERR-MANUFACTURER-NOT-AUTHORIZED (err u106))

;; Quality rating constants
(define-constant MIN-QUALITY-RATING u1)
(define-constant MAX-QUALITY-RATING u10)
(define-constant CERTIFICATION-VALIDITY-PERIOD u8760) ;; 1 year in blocks

;; Material type constants
(define-constant MATERIAL-TYPE-STRUCTURAL u1)
(define-constant MATERIAL-TYPE-FINISHING u2)
(define-constant MATERIAL-TYPE-MEP u3)
(define-constant MATERIAL-TYPE-INSULATION u4)
(define-constant MATERIAL-TYPE-SAFETY u5)

;; Data Variables
(define-data-var total-materials-registered uint u0)
(define-data-var total-certificates-issued uint u0)
(define-data-var contract-active bool true)

;; Data Maps
(define-map material-registry
  { material-id: uint }
  {
    manufacturer: principal,
    material-type: uint,
    specifications: (string-ascii 200),
    batch-number: (string-ascii 50),
    manufacturing-date: uint,
    registration-date: uint,
    active: bool
  }
)

(define-map quality-certificates
  { material-id: uint, certificate-id: uint }
  {
    quality-rating: uint,
    compliance-standards: (list 10 (string-ascii 50)),
    testing-laboratory: principal,
    issue-date: uint,
    expiry-date: uint,
    certificate-status: (string-ascii 20),
    test-results: (string-ascii 300)
  }
)

(define-map manufacturer-approvals
  { manufacturer: principal }
  {
    company-name: (string-ascii 100),
    approval-date: uint,
    license-number: (string-ascii 50),
    authorized-materials: (list 20 uint),
    certification-level: uint,
    active: bool
  }
)

(define-map testing-laboratory-registry
  { laboratory: principal }
  {
    lab-name: (string-ascii 100),
    accreditation-number: (string-ascii 50),
    authorized-tests: (list 20 (string-ascii 50)),
    registration-date: uint,
    active: bool
  }
)

(define-map user-permissions
  { address: principal }
  { 
    can-register-materials: bool, 
    can-issue-certificates: bool, 
    can-approve-manufacturers: bool,
    is-inspector: bool,
    is-admin: bool 
  }
)

;; Certificate ID counter
(define-data-var next-certificate-id uint u1)

;; Authorization Functions
(define-private (is-contract-owner (caller principal))
  (is-eq caller CONTRACT-OWNER)
)

(define-private (has-admin-permission (caller principal))
  (or (is-contract-owner caller)
      (default-to false (get is-admin (map-get? user-permissions { address: caller }))))
)

(define-private (can-register-materials (caller principal))
  (or (has-admin-permission caller)
      (default-to false (get can-register-materials (map-get? user-permissions { address: caller }))))
)

(define-private (can-issue-certificates (caller principal))
  (or (has-admin-permission caller)
      (default-to false (get can-issue-certificates (map-get? user-permissions { address: caller }))))
)

(define-private (is-inspector (caller principal))
  (or (has-admin-permission caller)
      (default-to false (get is-inspector (map-get? user-permissions { address: caller }))))
)

;; Validation Functions
(define-private (is-valid-quality-rating (rating uint))
  (and (>= rating MIN-QUALITY-RATING) (<= rating MAX-QUALITY-RATING))
)

(define-private (is-valid-material-type (material-type uint))
  (and (>= material-type u1) (<= material-type u5))
)

(define-private (is-manufacturer-authorized (manufacturer principal))
  (default-to false (get active (map-get? manufacturer-approvals { manufacturer: manufacturer })))
)

(define-private (is-laboratory-authorized (laboratory principal))
  (default-to false (get active (map-get? testing-laboratory-registry { laboratory: laboratory })))
)

;; Public Functions

;; Register a new material for certification
(define-public (register-material
  (material-id uint)
  (manufacturer principal)
  (material-type uint)
  (specifications (string-ascii 200))
  (batch-number (string-ascii 50))
  (manufacturing-date uint)
)
  (begin
    (asserts! (can-register-materials tx-sender) ERR-UNAUTHORIZED)
    (asserts! (is-none (map-get? material-registry { material-id: material-id })) ERR-MATERIAL-ALREADY-EXISTS)
    (asserts! (is-valid-material-type material-type) ERR-INVALID-MATERIAL-DATA)
    (asserts! (is-manufacturer-authorized manufacturer) ERR-MANUFACTURER-NOT-AUTHORIZED)
    (asserts! (> (len specifications) u0) ERR-INVALID-MATERIAL-DATA)
    
    (map-set material-registry
      { material-id: material-id }
      {
        manufacturer: manufacturer,
        material-type: material-type,
        specifications: specifications,
        batch-number: batch-number,
        manufacturing-date: manufacturing-date,
        registration-date: block-height,
        active: true
      }
    )
    
    (var-set total-materials-registered (+ (var-get total-materials-registered) u1))
    (ok material-id)
  )
)

;; Issue quality certificate for a material
(define-public (issue-certificate
  (material-id uint)
  (quality-rating uint)
  (compliance-standards (list 10 (string-ascii 50)))
  (test-results (string-ascii 300))
)
  (begin
    (asserts! (can-issue-certificates tx-sender) ERR-UNAUTHORIZED)
    (asserts! (is-some (map-get? material-registry { material-id: material-id })) ERR-MATERIAL-NOT-FOUND)
    (asserts! (is-valid-quality-rating quality-rating) ERR-INVALID-RATING)
    (asserts! (is-laboratory-authorized tx-sender) ERR-UNAUTHORIZED)
    (asserts! (> (len compliance-standards) u0) ERR-INVALID-MATERIAL-DATA)
    
    (let (
      (certificate-id (var-get next-certificate-id))
      (issue-date block-height)
      (expiry-date (+ block-height CERTIFICATION-VALIDITY-PERIOD))
    )
    
    (map-set quality-certificates
      { material-id: material-id, certificate-id: certificate-id }
      {
        quality-rating: quality-rating,
        compliance-standards: compliance-standards,
        testing-laboratory: tx-sender,
        issue-date: issue-date,
        expiry-date: expiry-date,
        certificate-status: "active",
        test-results: test-results
      }
    )
    
    (var-set next-certificate-id (+ certificate-id u1))
    (var-set total-certificates-issued (+ (var-get total-certificates-issued) u1))
    (ok certificate-id)
    )
  )
)

;; Approve manufacturer for material certification
(define-public (approve-manufacturer
  (manufacturer principal)
  (company-name (string-ascii 100))
  (license-number (string-ascii 50))
  (authorized-materials (list 20 uint))
  (certification-level uint)
)
  (begin
    (asserts! (has-admin-permission tx-sender) ERR-UNAUTHORIZED)
    (asserts! (> (len company-name) u0) ERR-INVALID-MATERIAL-DATA)
    (asserts! (> (len license-number) u0) ERR-INVALID-MATERIAL-DATA)
    (asserts! (> (len authorized-materials) u0) ERR-INVALID-MATERIAL-DATA)
    
    (map-set manufacturer-approvals
      { manufacturer: manufacturer }
      {
        company-name: company-name,
        approval-date: block-height,
        license-number: license-number,
        authorized-materials: authorized-materials,
        certification-level: certification-level,
        active: true
      }
    )
    (ok true)
  )
)

;; Register testing laboratory
(define-public (register-laboratory
  (laboratory principal)
  (lab-name (string-ascii 100))
  (accreditation-number (string-ascii 50))
  (authorized-tests (list 20 (string-ascii 50)))
)
  (begin
    (asserts! (has-admin-permission tx-sender) ERR-UNAUTHORIZED)
    (asserts! (> (len lab-name) u0) ERR-INVALID-MATERIAL-DATA)
    (asserts! (> (len authorized-tests) u0) ERR-INVALID-MATERIAL-DATA)
    
    (map-set testing-laboratory-registry
      { laboratory: laboratory }
      {
        lab-name: lab-name,
        accreditation-number: accreditation-number,
        authorized-tests: authorized-tests,
        registration-date: block-height,
        active: true
      }
    )
    (ok true)
  )
)

;; Grant user permissions
(define-public (grant-permissions
  (address principal)
  (can-register bool)
  (can-certify bool)
  (can-approve bool)
  (inspector bool)
  (admin bool)
)
  (begin
    (asserts! (has-admin-permission tx-sender) ERR-UNAUTHORIZED)
    
    (map-set user-permissions
      { address: address }
      {
        can-register-materials: can-register,
        can-issue-certificates: can-certify,
        can-approve-manufacturers: can-approve,
        is-inspector: inspector,
        is-admin: admin
      }
    )
    (ok true)
  )
)

;; Read-only Functions

;; Get material information
(define-read-only (get-material-info (material-id uint))
  (map-get? material-registry { material-id: material-id })
)

;; Get quality certificate
(define-read-only (get-certificate (material-id uint) (certificate-id uint))
  (map-get? quality-certificates { material-id: material-id, certificate-id: certificate-id })
)

;; Verify material certification
(define-read-only (verify-certification (material-id uint))
  (match (map-get? material-registry { material-id: material-id })
    material (some {
      material-id: material-id,
      manufacturer: (get manufacturer material),
      active: (get active material),
      registration-date: (get registration-date material)
    })
    none
  )
)

;; Get manufacturer approval status
(define-read-only (get-manufacturer-approval (manufacturer principal))
  (map-get? manufacturer-approvals { manufacturer: manufacturer })
)

;; Get laboratory information
(define-read-only (get-laboratory-info (laboratory principal))
  (map-get? testing-laboratory-registry { laboratory: laboratory })
)

;; Get user permissions
(define-read-only (get-user-permissions (address principal))
  (map-get? user-permissions { address: address })
)

;; Get contract statistics
(define-read-only (get-contract-stats)
  {
    total-materials: (var-get total-materials-registered),
    total-certificates: (var-get total-certificates-issued),
    contract-active: (var-get contract-active)
  }
)

;; Check if certificate is valid
(define-read-only (is-certificate-valid (material-id uint) (certificate-id uint))
  (match (map-get? quality-certificates { material-id: material-id, certificate-id: certificate-id })
    certificate (and
      (is-eq (get certificate-status certificate) "active")
      (> (get expiry-date certificate) block-height)
    )
    false
  )
)

