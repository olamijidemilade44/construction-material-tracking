
;; Delivery Verifier Contract for Construction Material Tracking
;; Verifies material deliveries and quantities

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-UNAUTHORIZED (err u200))
(define-constant ERR-DELIVERY-NOT-FOUND (err u201))
(define-constant ERR-INVALID-DELIVERY-DATA (err u202))
(define-constant ERR-DELIVERY-ALREADY-EXISTS (err u203))
(define-constant ERR-INVALID-QUANTITY (err u204))
(define-constant ERR-INVALID-CONDITION-RATING (err u205))
(define-constant ERR-DELIVERY-ALREADY-CONFIRMED (err u206))

;; Delivery status constants
(define-constant STATUS-SCHEDULED u1)
(define-constant STATUS-IN-TRANSIT u2)
(define-constant STATUS-DELIVERED u3)
(define-constant STATUS-CONFIRMED u4)
(define-constant STATUS-REJECTED u5)

;; Condition rating constants
(define-constant MIN-CONDITION-RATING u1)
(define-constant MAX-CONDITION-RATING u10)
(define-constant ACCEPTABLE-CONDITION-THRESHOLD u6)

;; Data Variables
(define-data-var total-deliveries-scheduled uint u0)
(define-data-var total-deliveries-confirmed uint u0)
(define-data-var total-deliveries-rejected uint u0)
(define-data-var contract-active bool true)

;; Data Maps
(define-map delivery-schedules
  { delivery-id: uint }
  {
    material-id: uint,
    supplier: principal,
    destination: (string-ascii 100),
    scheduled-quantity: uint,
    scheduled-date: uint,
    delivery-status: uint,
    delivery-method: (string-ascii 50),
    priority-level: uint,
    created-date: uint
  }
)

(define-map delivery-confirmations
  { delivery-id: uint }
  {
    actual-quantity: uint,
    condition-rating: uint,
    receiver: principal,
    confirmation-date: uint,
    inspection-notes: (string-ascii 300),
    damage-reported: bool,
    acceptance-status: bool,
    quality-inspector: (optional principal)
  }
)

(define-map supplier-registry
  { supplier: principal }
  {
    company-name: (string-ascii 100),
    license-number: (string-ascii 50),
    authorized-materials: (list 20 uint),
    delivery-rating: uint,
    total-deliveries: uint,
    successful-deliveries: uint,
    registration-date: uint,
    active: bool
  }
)

(define-map delivery-tracking
  { delivery-id: uint }
  {
    current-location: (string-ascii 100),
    estimated-arrival: uint,
    carrier: (string-ascii 100),
    tracking-number: (string-ascii 50),
    last-update: uint,
    transport-conditions: (string-ascii 200)
  }
)

(define-map user-permissions
  { address: principal }
  {
    can-schedule-deliveries: bool,
    can-confirm-deliveries: bool,
    can-track-shipments: bool,
    is-quality-inspector: bool,
    is-admin: bool
  }
)

;; Authorization Functions
(define-private (is-contract-owner (caller principal))
  (is-eq caller CONTRACT-OWNER)
)

(define-private (has-admin-permission (caller principal))
  (or (is-contract-owner caller)
      (default-to false (get is-admin (map-get? user-permissions { address: caller }))))
)

(define-private (can-schedule-deliveries (caller principal))
  (or (has-admin-permission caller)
      (default-to false (get can-schedule-deliveries (map-get? user-permissions { address: caller }))))
)

(define-private (can-confirm-deliveries (caller principal))
  (or (has-admin-permission caller)
      (default-to false (get can-confirm-deliveries (map-get? user-permissions { address: caller }))))
)

(define-private (can-track-shipments (caller principal))
  (or (has-admin-permission caller)
      (default-to false (get can-track-shipments (map-get? user-permissions { address: caller }))))
)

(define-private (is-quality-inspector (caller principal))
  (or (has-admin-permission caller)
      (default-to false (get is-quality-inspector (map-get? user-permissions { address: caller }))))
)

;; Validation Functions
(define-private (is-valid-condition-rating (rating uint))
  (and (>= rating MIN-CONDITION-RATING) (<= rating MAX-CONDITION-RATING))
)

(define-private (is-supplier-registered (supplier principal))
  (default-to false (get active (map-get? supplier-registry { supplier: supplier })))
)

(define-private (is-delivery-scheduled (delivery-id uint))
  (is-some (map-get? delivery-schedules { delivery-id: delivery-id }))
)

;; Public Functions

;; Schedule a new delivery
(define-public (schedule-delivery
  (delivery-id uint)
  (material-id uint)
  (supplier principal)
  (destination (string-ascii 100))
  (scheduled-quantity uint)
  (scheduled-date uint)
  (delivery-method (string-ascii 50))
  (priority-level uint)
)
  (begin
    (asserts! (can-schedule-deliveries tx-sender) ERR-UNAUTHORIZED)
    (asserts! (is-none (map-get? delivery-schedules { delivery-id: delivery-id })) ERR-DELIVERY-ALREADY-EXISTS)
    (asserts! (is-supplier-registered supplier) ERR-UNAUTHORIZED)
    (asserts! (> scheduled-quantity u0) ERR-INVALID-QUANTITY)
    (asserts! (> (len destination) u0) ERR-INVALID-DELIVERY-DATA)
    
    (map-set delivery-schedules
      { delivery-id: delivery-id }
      {
        material-id: material-id,
        supplier: supplier,
        destination: destination,
        scheduled-quantity: scheduled-quantity,
        scheduled-date: scheduled-date,
        delivery-status: STATUS-SCHEDULED,
        delivery-method: delivery-method,
        priority-level: priority-level,
        created-date: block-height
      }
    )
    
    (var-set total-deliveries-scheduled (+ (var-get total-deliveries-scheduled) u1))
    (ok delivery-id)
  )
)

;; Confirm delivery receipt
(define-public (confirm-delivery
  (delivery-id uint)
  (actual-quantity uint)
  (condition-rating uint)
  (inspection-notes (string-ascii 300))
  (damage-reported bool)
)
  (begin
    (asserts! (can-confirm-deliveries tx-sender) ERR-UNAUTHORIZED)
    (asserts! (is-delivery-scheduled delivery-id) ERR-DELIVERY-NOT-FOUND)
    (asserts! (is-none (map-get? delivery-confirmations { delivery-id: delivery-id })) ERR-DELIVERY-ALREADY-CONFIRMED)
    (asserts! (is-valid-condition-rating condition-rating) ERR-INVALID-CONDITION-RATING)
    (asserts! (> actual-quantity u0) ERR-INVALID-QUANTITY)
    
    (let (
      (acceptance-status (and (>= condition-rating ACCEPTABLE-CONDITION-THRESHOLD) (not damage-reported)))
      (quality-inspector (if (is-quality-inspector tx-sender) (some tx-sender) none))
    )
    
    (map-set delivery-confirmations
      { delivery-id: delivery-id }
      {
        actual-quantity: actual-quantity,
        condition-rating: condition-rating,
        receiver: tx-sender,
        confirmation-date: block-height,
        inspection-notes: inspection-notes,
        damage-reported: damage-reported,
        acceptance-status: acceptance-status,
        quality-inspector: quality-inspector
      }
    )
    
    ;; Update delivery status
    (match (map-get? delivery-schedules { delivery-id: delivery-id })
      schedule (begin
        (map-set delivery-schedules
          { delivery-id: delivery-id }
          (merge schedule { delivery-status: (if acceptance-status STATUS-CONFIRMED STATUS-REJECTED) })
        )
        
        ;; Update supplier statistics
        (match (map-get? supplier-registry { supplier: (get supplier schedule) })
          registry (map-set supplier-registry
            { supplier: (get supplier schedule) }
            (merge registry {
              total-deliveries: (+ (get total-deliveries registry) u1),
              successful-deliveries: (+ (get successful-deliveries registry) (if acceptance-status u1 u0))
            })
          )
          false
        )
        
        (if acceptance-status
          (var-set total-deliveries-confirmed (+ (var-get total-deliveries-confirmed) u1))
          (var-set total-deliveries-rejected (+ (var-get total-deliveries-rejected) u1))
        )
        
        (ok acceptance-status)
      )
      ERR-DELIVERY-NOT-FOUND
    )
    )
  )
)

;; Update delivery tracking information
(define-public (update-tracking
  (delivery-id uint)
  (current-location (string-ascii 100))
  (estimated-arrival uint)
  (carrier (string-ascii 100))
  (tracking-number (string-ascii 50))
  (transport-conditions (string-ascii 200))
)
  (begin
    (asserts! (can-track-shipments tx-sender) ERR-UNAUTHORIZED)
    (asserts! (is-delivery-scheduled delivery-id) ERR-DELIVERY-NOT-FOUND)
    (asserts! (> (len current-location) u0) ERR-INVALID-DELIVERY-DATA)
    
    (map-set delivery-tracking
      { delivery-id: delivery-id }
      {
        current-location: current-location,
        estimated-arrival: estimated-arrival,
        carrier: carrier,
        tracking-number: tracking-number,
        last-update: block-height,
        transport-conditions: transport-conditions
      }
    )
    
    ;; Update delivery status to in-transit
    (match (map-get? delivery-schedules { delivery-id: delivery-id })
      schedule (map-set delivery-schedules
        { delivery-id: delivery-id }
        (merge schedule { delivery-status: STATUS-IN-TRANSIT })
      )
      false
    )
    
    (ok true)
  )
)

;; Register supplier
(define-public (register-supplier
  (supplier principal)
  (company-name (string-ascii 100))
  (license-number (string-ascii 50))
  (authorized-materials (list 20 uint))
)
  (begin
    (asserts! (has-admin-permission tx-sender) ERR-UNAUTHORIZED)
    (asserts! (> (len company-name) u0) ERR-INVALID-DELIVERY-DATA)
    (asserts! (> (len license-number) u0) ERR-INVALID-DELIVERY-DATA)
    (asserts! (> (len authorized-materials) u0) ERR-INVALID-DELIVERY-DATA)
    
    (map-set supplier-registry
      { supplier: supplier }
      {
        company-name: company-name,
        license-number: license-number,
        authorized-materials: authorized-materials,
        delivery-rating: u100,
        total-deliveries: u0,
        successful-deliveries: u0,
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
  (schedule bool)
  (confirm bool)
  (track bool)
  (inspector bool)
  (admin bool)
)
  (begin
    (asserts! (has-admin-permission tx-sender) ERR-UNAUTHORIZED)
    
    (map-set user-permissions
      { address: address }
      {
        can-schedule-deliveries: schedule,
        can-confirm-deliveries: confirm,
        can-track-shipments: track,
        is-quality-inspector: inspector,
        is-admin: admin
      }
    )
    (ok true)
  )
)

;; Read-only Functions

;; Get delivery schedule
(define-read-only (get-delivery-schedule (delivery-id uint))
  (map-get? delivery-schedules { delivery-id: delivery-id })
)

;; Get delivery confirmation
(define-read-only (get-delivery-confirmation (delivery-id uint))
  (map-get? delivery-confirmations { delivery-id: delivery-id })
)

;; Get delivery tracking information
(define-read-only (get-delivery-tracking (delivery-id uint))
  (map-get? delivery-tracking { delivery-id: delivery-id })
)

;; Get delivery status
(define-read-only (get-delivery-status (delivery-id uint))
  (match (map-get? delivery-schedules { delivery-id: delivery-id })
    schedule (some (get delivery-status schedule))
    none
  )
)

;; Get supplier information
(define-read-only (get-supplier-info (supplier principal))
  (map-get? supplier-registry { supplier: supplier })
)

;; Get user permissions
(define-read-only (get-user-permissions (address principal))
  (map-get? user-permissions { address: address })
)

;; Get contract statistics
(define-read-only (get-contract-stats)
  {
    total-scheduled: (var-get total-deliveries-scheduled),
    total-confirmed: (var-get total-deliveries-confirmed),
    total-rejected: (var-get total-deliveries-rejected),
    contract-active: (var-get contract-active)
  }
)

;; Check delivery acceptance
(define-read-only (is-delivery-accepted (delivery-id uint))
  (default-to false (get acceptance-status (map-get? delivery-confirmations { delivery-id: delivery-id })))
)

