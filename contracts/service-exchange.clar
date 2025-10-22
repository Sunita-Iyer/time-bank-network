;; Service Exchange Contract
;; Manages time-based service exchange for community time banking

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-not-found (err u100))
(define-constant err-unauthorized (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-insufficient-balance (err u104))
(define-constant err-service-not-available (err u105))
(define-constant err-already-completed (err u106))
(define-constant err-invalid-rating (err u107))

;; Data Variables
(define-data-var service-counter uint u0)
(define-data-var request-counter uint u0)
(define-data-var exchange-counter uint u0)

;; Data Maps
(define-map members 
  principal 
  {
    name: (string-ascii 50),
    time-balance: uint,
    services-given: uint,
    services-received: uint,
    total-hours-given: uint,
    total-hours-received: uint,
    rating-sum: uint,
    rating-count: uint,
    active: bool,
    joined-at: uint
  }
)

(define-map services
  uint
  {
    provider: principal,
    title: (string-ascii 100),
    description: (string-utf8 500),
    category: (string-ascii 30),
    hours-available: uint,
    active: bool,
    created-at: uint
  }
)

(define-map service-requests
  uint
  {
    requester: principal,
    title: (string-ascii 100),
    description: (string-utf8 500),
    category: (string-ascii 30),
    hours-needed: uint,
    status: (string-ascii 20),
    created-at: uint
  }
)

(define-map exchanges
  uint
  {
    provider: principal,
    receiver: principal,
    service-id: (optional uint),
    request-id: (optional uint),
    hours: uint,
    description: (string-utf8 500),
    completed: bool,
    rated: bool,
    completed-at: (optional uint),
    created-at: uint
  }
)

(define-map service-ratings
  { exchange-id: uint }
  {
    rating: uint,
    feedback: (string-utf8 300),
    rated-by: principal,
    rated-at: uint
  }
)

;; Private Functions
(define-private (transfer-time-credits (from principal) (to principal) (amount uint))
  (let (
    (from-member (unwrap! (map-get? members from) err-not-found))
    (to-member (unwrap! (map-get? members to) err-not-found))
  )
    (asserts! (>= (get time-balance from-member) amount) err-insufficient-balance)
    (map-set members from
      (merge from-member { 
        time-balance: (- (get time-balance from-member) amount),
        services-given: (+ (get services-given from-member) u1),
        total-hours-given: (+ (get total-hours-given from-member) amount)
      })
    )
    (map-set members to
      (merge to-member { 
        time-balance: (+ (get time-balance to-member) amount),
        services-received: (+ (get services-received to-member) u1),
        total-hours-received: (+ (get total-hours-received to-member) amount)
      })
    )
    (ok true)
  )
)

;; Public Functions
(define-public (register-member (name (string-ascii 50)))
  (let (
    (member-exists (is-some (map-get? members tx-sender)))
  )
    (asserts! (not member-exists) err-already-exists)
    (ok (map-set members tx-sender {
      name: name,
      time-balance: u10,
      services-given: u0,
      services-received: u0,
      total-hours-given: u0,
      total-hours-received: u0,
      rating-sum: u0,
      rating-count: u0,
      active: true,
      joined-at: stacks-block-height
    }))
  )
)

(define-public (create-service (title (string-ascii 100)) (description (string-utf8 500)) (category (string-ascii 30)) (hours-available uint))
  (let (
    (service-id (+ (var-get service-counter) u1))
  )
    (asserts! (is-some (map-get? members tx-sender)) err-not-found)
    (asserts! (> hours-available u0) err-invalid-amount)
    (map-set services service-id {
      provider: tx-sender,
      title: title,
      description: description,
      category: category,
      hours-available: hours-available,
      active: true,
      created-at: stacks-block-height
    })
    (var-set service-counter service-id)
    (ok service-id)
  )
)

(define-public (create-request (title (string-ascii 100)) (description (string-utf8 500)) (category (string-ascii 30)) (hours-needed uint))
  (let (
    (request-id (+ (var-get request-counter) u1))
  )
    (asserts! (is-some (map-get? members tx-sender)) err-not-found)
    (asserts! (> hours-needed u0) err-invalid-amount)
    (map-set service-requests request-id {
      requester: tx-sender,
      title: title,
      description: description,
      category: category,
      hours-needed: hours-needed,
      status: "open",
      created-at: stacks-block-height
    })
    (var-set request-counter request-id)
    (ok request-id)
  )
)

(define-public (fulfill-request (request-id uint))
  (let (
    (request (unwrap! (map-get? service-requests request-id) err-not-found))
    (exchange-id (+ (var-get exchange-counter) u1))
  )
    (asserts! (is-some (map-get? members tx-sender)) err-not-found)
    (asserts! (not (is-eq tx-sender (get requester request))) err-unauthorized)
    (asserts! (is-eq (get status request) "open") err-service-not-available)
    (map-set service-requests request-id
      (merge request { status: "in-progress" })
    )
    (map-set exchanges exchange-id {
      provider: tx-sender,
      receiver: (get requester request),
      service-id: none,
      request-id: (some request-id),
      hours: (get hours-needed request),
      description: (get description request),
      completed: false,
      rated: false,
      completed-at: none,
      created-at: stacks-block-height
    })
    (var-set exchange-counter exchange-id)
    (ok exchange-id)
  )
)

(define-public (complete-exchange (exchange-id uint))
  (let (
    (exchange (unwrap! (map-get? exchanges exchange-id) err-not-found))
  )
    (asserts! (is-eq tx-sender (get receiver exchange)) err-unauthorized)
    (asserts! (not (get completed exchange)) err-already-completed)
    (try! (transfer-time-credits (get receiver exchange) (get provider exchange) (get hours exchange)))
    (map-set exchanges exchange-id
      (merge exchange { 
        completed: true,
        completed-at: (some stacks-block-height)
      })
    )
    (match (get request-id exchange)
      request-id (map-set service-requests request-id
        (merge (unwrap! (map-get? service-requests request-id) err-not-found) { status: "completed" })
      )
      true
    )
    (ok true)
  )
)

(define-public (rate-service (exchange-id uint) (rating uint) (feedback (string-utf8 300)))
  (let (
    (exchange (unwrap! (map-get? exchanges exchange-id) err-not-found))
    (provider-data (unwrap! (map-get? members (get provider exchange)) err-not-found))
  )
    (asserts! (is-eq tx-sender (get receiver exchange)) err-unauthorized)
    (asserts! (get completed exchange) err-service-not-available)
    (asserts! (not (get rated exchange)) err-already-exists)
    (asserts! (and (>= rating u1) (<= rating u5)) err-invalid-rating)
    (map-set service-ratings { exchange-id: exchange-id } {
      rating: rating,
      feedback: feedback,
      rated-by: tx-sender,
      rated-at: stacks-block-height
    })
    (map-set exchanges exchange-id
      (merge exchange { rated: true })
    )
    (map-set members (get provider exchange)
      (merge provider-data {
        rating-sum: (+ (get rating-sum provider-data) rating),
        rating-count: (+ (get rating-count provider-data) u1)
      })
    )
    (ok true)
  )
)

(define-public (toggle-service-status (service-id uint))
  (let (
    (service (unwrap! (map-get? services service-id) err-not-found))
  )
    (asserts! (is-eq tx-sender (get provider service)) err-unauthorized)
    (ok (map-set services service-id
      (merge service { active: (not (get active service)) })
    ))
  )
)

;; Read-only Functions
(define-read-only (get-member (member principal))
  (ok (map-get? members member))
)

(define-read-only (get-service (service-id uint))
  (ok (map-get? services service-id))
)

(define-read-only (get-request (request-id uint))
  (ok (map-get? service-requests request-id))
)

(define-read-only (get-exchange (exchange-id uint))
  (ok (map-get? exchanges exchange-id))
)

(define-read-only (get-rating (exchange-id uint))
  (ok (map-get? service-ratings { exchange-id: exchange-id }))
)

(define-read-only (get-member-rating (member principal))
  (match (map-get? members member)
    member-data 
      (if (> (get rating-count member-data) u0)
        (ok (some (/ (get rating-sum member-data) (get rating-count member-data))))
        (ok none)
      )
    (ok none)
  )
)

(define-read-only (get-time-balance (member principal))
  (match (map-get? members member)
    member-data (ok (some (get time-balance member-data)))
    (ok none)
  )
)

(define-read-only (get-service-counter)
  (ok (var-get service-counter))
)

(define-read-only (get-request-counter)
  (ok (var-get request-counter))
)

(define-read-only (get-exchange-counter)
  (ok (var-get exchange-counter))
)

;; title: service-exchange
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

