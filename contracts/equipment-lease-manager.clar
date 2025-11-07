;; Equipment Lease Manager
;; Manages equipment rentals, maintenance, usage tracking, payments, and delivery logistics

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-status (err u103))
(define-constant err-invalid-params (err u104))
(define-constant err-not-available (err u105))
(define-constant err-lease-active (err u106))
(define-constant err-payment-insufficient (err u107))

;; Data Variables
(define-data-var equipment-nonce uint u0)
(define-data-var lease-nonce uint u0)
(define-data-var usage-nonce uint u0)
(define-data-var maintenance-nonce uint u0)
(define-data-var payment-nonce uint u0)

;; Data Maps
(define-map equipment
    uint
    {
        owner: principal,
        name: (string-ascii 100),
        equipment-type: (string-ascii 50),
        description: (string-ascii 200),
        hourly-rate: uint,
        daily-rate: uint,
        capacity: (string-ascii 50),
        location: (string-ascii 100),
        available: bool,
        condition: (string-ascii 20),
        total-hours: uint,
        registered-at: uint
    }
)

(define-map leases
    uint
    {
        equipment-id: uint,
        lessee: principal,
        start-date: uint,
        end-date: uint,
        job-site: (string-ascii 200),
        deposit-amount: uint,
        total-cost: uint,
        status: (string-ascii 20),
        approved-by: (optional principal),
        created-at: uint,
        completed-at: (optional uint)
    }
)

(define-map usage-records
    uint
    {
        lease-id: uint,
        equipment-id: uint,
        hours-used: uint,
        operator: principal,
        date: uint,
        notes: (string-ascii 200)
    }
)

(define-map maintenance-records
    uint
    {
        equipment-id: uint,
        service-type: (string-ascii 50),
        description: (string-ascii 200),
        performed-by: principal,
        service-date: uint,
        next-service-hours: uint,
        cost: uint
    }
)

(define-map payments
    uint
    {
        lease-id: uint,
        payer: principal,
        amount: uint,
        payment-type: (string-ascii 20),
        payment-date: uint,
        status: (string-ascii 20)
    }
)

(define-map equipment-owners principal (list 50 uint))
(define-map lessee-leases principal (list 100 uint))
(define-map equipment-leases uint (list 50 uint))
(define-map lease-usage uint (list 200 uint))
(define-map equipment-maintenance uint (list 100 uint))
(define-map lease-payments uint (list 20 uint))

;; Read-only functions
(define-read-only (get-equipment (equipment-id uint))
    (ok (map-get? equipment equipment-id))
)

(define-read-only (get-lease (lease-id uint))
    (ok (map-get? leases lease-id))
)

(define-read-only (get-usage-record (usage-id uint))
    (ok (map-get? usage-records usage-id))
)

(define-read-only (get-maintenance-record (maintenance-id uint))
    (ok (map-get? maintenance-records maintenance-id))
)

(define-read-only (get-payment (payment-id uint))
    (ok (map-get? payments payment-id))
)

(define-read-only (get-owner-equipment (owner principal))
    (ok (default-to (list) (map-get? equipment-owners owner)))
)

(define-read-only (get-lessee-leases-list (lessee principal))
    (ok (default-to (list) (map-get? lessee-leases lessee)))
)

(define-read-only (get-equipment-leases-list (equipment-id uint))
    (ok (default-to (list) (map-get? equipment-leases equipment-id)))
)

(define-read-only (get-lease-usage-list (lease-id uint))
    (ok (default-to (list) (map-get? lease-usage lease-id)))
)

(define-read-only (get-equipment-maintenance-list (equipment-id uint))
    (ok (default-to (list) (map-get? equipment-maintenance equipment-id)))
)

(define-read-only (get-equipment-nonce)
    (ok (var-get equipment-nonce))
)

(define-read-only (get-lease-nonce)
    (ok (var-get lease-nonce))
)

;; Public functions

;; Register equipment
(define-public (register-equipment
    (name (string-ascii 100))
    (equipment-type (string-ascii 50))
    (description (string-ascii 200))
    (hourly-rate uint)
    (daily-rate uint)
    (capacity (string-ascii 50))
    (location (string-ascii 100)))
    (let
        (
            (equipment-id (+ (var-get equipment-nonce) u1))
        )
        (asserts! (> hourly-rate u0) err-invalid-params)
        (asserts! (> daily-rate u0) err-invalid-params)
        
        (map-set equipment equipment-id {
            owner: tx-sender,
            name: name,
            equipment-type: equipment-type,
            description: description,
            hourly-rate: hourly-rate,
            daily-rate: daily-rate,
            capacity: capacity,
            location: location,
            available: true,
            condition: "good",
            total-hours: u0,
            registered-at: block-height
        })
        
        (map-set equipment-owners tx-sender
            (unwrap-panic (as-max-len?
                (append (default-to (list) (map-get? equipment-owners tx-sender)) equipment-id)
                u50)))
        
        (var-set equipment-nonce equipment-id)
        (ok equipment-id)
    )
)

;; Request lease
(define-public (request-lease
    (equipment-id uint)
    (start-date uint)
    (end-date uint)
    (job-site (string-ascii 200))
    (deposit-amount uint))
    (let
        (
            (lease-id (+ (var-get lease-nonce) u1))
            (equip-data (unwrap! (map-get? equipment equipment-id) err-not-found))
            (duration (- end-date start-date))
            (total-cost (* (get daily-rate equip-data) duration))
        )
        (asserts! (get available equip-data) err-not-available)
        (asserts! (> end-date start-date) err-invalid-params)
        (asserts! (>= deposit-amount (/ total-cost u2)) err-invalid-params)
        
        (map-set leases lease-id {
            equipment-id: equipment-id,
            lessee: tx-sender,
            start-date: start-date,
            end-date: end-date,
            job-site: job-site,
            deposit-amount: deposit-amount,
            total-cost: total-cost,
            status: "pending",
            approved-by: none,
            created-at: block-height,
            completed-at: none
        })
        
        (map-set lessee-leases tx-sender
            (unwrap-panic (as-max-len?
                (append (default-to (list) (map-get? lessee-leases tx-sender)) lease-id)
                u100)))
        
        (map-set equipment-leases equipment-id
            (unwrap-panic (as-max-len?
                (append (default-to (list) (map-get? equipment-leases equipment-id)) lease-id)
                u50)))
        
        (var-set lease-nonce lease-id)
        (ok lease-id)
    )
)

;; Approve lease
(define-public (approve-lease (lease-id uint))
    (let
        (
            (lease-data (unwrap! (map-get? leases lease-id) err-not-found))
            (equip-data (unwrap! (map-get? equipment (get equipment-id lease-data)) err-not-found))
        )
        (asserts! (is-eq tx-sender (get owner equip-data)) err-unauthorized)
        (asserts! (is-eq (get status lease-data) "pending") err-invalid-status)
        
        (map-set leases lease-id (merge lease-data {
            status: "approved",
            approved-by: (some tx-sender)
        }))
        
        (map-set equipment (get equipment-id lease-data) (merge equip-data {
            available: false
        }))
        
        (ok true)
    )
)

;; Reject lease
(define-public (reject-lease (lease-id uint))
    (let
        (
            (lease-data (unwrap! (map-get? leases lease-id) err-not-found))
            (equip-data (unwrap! (map-get? equipment (get equipment-id lease-data)) err-not-found))
        )
        (asserts! (is-eq tx-sender (get owner equip-data)) err-unauthorized)
        (asserts! (is-eq (get status lease-data) "pending") err-invalid-status)
        
        (map-set leases lease-id (merge lease-data {
            status: "rejected"
        }))
        
        (ok true)
    )
)

;; Record usage
(define-public (record-usage
    (lease-id uint)
    (hours-used uint)
    (operator principal)
    (notes (string-ascii 200)))
    (let
        (
            (lease-data (unwrap! (map-get? leases lease-id) err-not-found))
            (usage-id (+ (var-get usage-nonce) u1))
            (equip-data (unwrap! (map-get? equipment (get equipment-id lease-data)) err-not-found))
        )
        (asserts! (or (is-eq tx-sender (get lessee lease-data))
                     (is-eq tx-sender (get owner equip-data))) err-unauthorized)
        (asserts! (is-eq (get status lease-data) "approved") err-invalid-status)
        (asserts! (> hours-used u0) err-invalid-params)
        
        (map-set usage-records usage-id {
            lease-id: lease-id,
            equipment-id: (get equipment-id lease-data),
            hours-used: hours-used,
            operator: operator,
            date: block-height,
            notes: notes
        })
        
        (map-set lease-usage lease-id
            (unwrap-panic (as-max-len?
                (append (default-to (list) (map-get? lease-usage lease-id)) usage-id)
                u200)))
        
        (map-set equipment (get equipment-id lease-data) (merge equip-data {
            total-hours: (+ (get total-hours equip-data) hours-used)
        }))
        
        (var-set usage-nonce usage-id)
        (ok usage-id)
    )
)

;; Schedule maintenance
(define-public (schedule-maintenance
    (equipment-id uint)
    (service-type (string-ascii 50))
    (description (string-ascii 200))
    (next-service-hours uint)
    (cost uint))
    (let
        (
            (equip-data (unwrap! (map-get? equipment equipment-id) err-not-found))
            (maintenance-id (+ (var-get maintenance-nonce) u1))
        )
        (asserts! (is-eq tx-sender (get owner equip-data)) err-unauthorized)
        
        (map-set maintenance-records maintenance-id {
            equipment-id: equipment-id,
            service-type: service-type,
            description: description,
            performed-by: tx-sender,
            service-date: block-height,
            next-service-hours: next-service-hours,
            cost: cost
        })
        
        (map-set equipment-maintenance equipment-id
            (unwrap-panic (as-max-len?
                (append (default-to (list) (map-get? equipment-maintenance equipment-id)) maintenance-id)
                u100)))
        
        (var-set maintenance-nonce maintenance-id)
        (ok maintenance-id)
    )
)

;; Process payment
(define-public (process-payment
    (lease-id uint)
    (amount uint)
    (payment-type (string-ascii 20)))
    (let
        (
            (lease-data (unwrap! (map-get? leases lease-id) err-not-found))
            (payment-id (+ (var-get payment-nonce) u1))
        )
        (asserts! (is-eq tx-sender (get lessee lease-data)) err-unauthorized)
        (asserts! (> amount u0) err-invalid-params)
        
        (map-set payments payment-id {
            lease-id: lease-id,
            payer: tx-sender,
            amount: amount,
            payment-type: payment-type,
            payment-date: block-height,
            status: "completed"
        })
        
        (map-set lease-payments lease-id
            (unwrap-panic (as-max-len?
                (append (default-to (list) (map-get? lease-payments lease-id)) payment-id)
                u20)))
        
        (var-set payment-nonce payment-id)
        (ok payment-id)
    )
)

;; Complete lease
(define-public (complete-lease (lease-id uint))
    (let
        (
            (lease-data (unwrap! (map-get? leases lease-id) err-not-found))
            (equip-data (unwrap! (map-get? equipment (get equipment-id lease-data)) err-not-found))
        )
        (asserts! (or (is-eq tx-sender (get lessee lease-data))
                     (is-eq tx-sender (get owner equip-data))) err-unauthorized)
        (asserts! (is-eq (get status lease-data) "approved") err-invalid-status)
        
        (map-set leases lease-id (merge lease-data {
            status: "completed",
            completed-at: (some block-height)
        }))
        
        (map-set equipment (get equipment-id lease-data) (merge equip-data {
            available: true
        }))
        
        (ok true)
    )
)

;; Update equipment availability
(define-public (update-equipment-availability (equipment-id uint) (available bool))
    (let
        (
            (equip-data (unwrap! (map-get? equipment equipment-id) err-not-found))
        )
        (asserts! (is-eq tx-sender (get owner equip-data)) err-unauthorized)
        
        (map-set equipment equipment-id (merge equip-data {
            available: available
        }))
        
        (ok true)
    )
)

;; Update equipment condition
(define-public (update-equipment-condition (equipment-id uint) (condition (string-ascii 20)))
    (let
        (
            (equip-data (unwrap! (map-get? equipment equipment-id) err-not-found))
        )
        (asserts! (is-eq tx-sender (get owner equip-data)) err-unauthorized)
        
        (map-set equipment equipment-id (merge equip-data {
            condition: condition
        }))
        
        (ok true)
    )
)

;; Update equipment location
(define-public (update-equipment-location (equipment-id uint) (location (string-ascii 100)))
    (let
        (
            (equip-data (unwrap! (map-get? equipment equipment-id) err-not-found))
        )
        (asserts! (is-eq tx-sender (get owner equip-data)) err-unauthorized)
        
        (map-set equipment equipment-id (merge equip-data {
            location: location
        }))
        
        (ok true)
    )
)

