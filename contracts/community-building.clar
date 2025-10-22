;; Community Building Contract
;; Manages social capital, recognition, and community engagement

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-not-found (err u200))
(define-constant err-unauthorized (err u201))
(define-constant err-already-exists (err u202))
(define-constant err-invalid-input (err u203))
(define-constant err-project-closed (err u204))
(define-constant err-already-joined (err u205))
(define-constant err-not-participant (err u206))

;; Data Variables
(define-data-var milestone-counter uint u0)
(define-data-var project-counter uint u0)
(define-data-var nonprofit-counter uint u0)
(define-data-var achievement-counter uint u0)

;; Data Maps
(define-map community-members
  principal
  {
    social-capital: uint,
    contributions: uint,
    projects-participated: uint,
    milestones-achieved: uint,
    recognition-points: uint,
    active: bool,
    joined-at: uint
  }
)

(define-map milestones
  uint
  {
    title: (string-ascii 100),
    description: (string-utf8 500),
    criteria: (string-utf8 300),
    reward-points: uint,
    category: (string-ascii 30),
    active: bool,
    created-by: principal,
    created-at: uint
  }
)

(define-map member-milestones
  { member: principal, milestone-id: uint }
  {
    achieved: bool,
    achieved-at: uint,
    verified-by: (optional principal)
  }
)

(define-map community-projects
  uint
  {
    organizer: principal,
    title: (string-ascii 100),
    description: (string-utf8 500),
    category: (string-ascii 30),
    total-hours-needed: uint,
    hours-contributed: uint,
    participant-count: uint,
    status: (string-ascii 20),
    start-height: uint,
    end-height: (optional uint)
  }
)

(define-map project-participants
  { project-id: uint, participant: principal }
  {
    hours-contributed: uint,
    joined-at: uint,
    contributions: uint
  }
)

(define-map nonprofits
  uint
  {
    name: (string-ascii 100),
    description: (string-utf8 500),
    contact: (string-ascii 100),
    category: (string-ascii 30),
    partnership-type: (string-ascii 50),
    active: bool,
    registered-by: principal,
    registered-at: uint
  }
)

(define-map nonprofit-opportunities
  { nonprofit-id: uint, opportunity-id: uint }
  {
    title: (string-ascii 100),
    description: (string-utf8 300),
    hours-needed: uint,
    active: bool,
    created-at: uint
  }
)

(define-map achievements
  uint
  {
    recipient: principal,
    title: (string-ascii 100),
    description: (string-utf8 300),
    achievement-type: (string-ascii 30),
    points-awarded: uint,
    awarded-by: principal,
    awarded-at: uint
  }
)

(define-map educational-resources
  uint
  {
    title: (string-ascii 100),
    content: (string-utf8 1000),
    topic: (string-ascii 50),
    resource-type: (string-ascii 30),
    created-by: principal,
    created-at: uint,
    views: uint
  }
)

;; Private Functions
(define-private (award-social-capital (member principal) (points uint))
  (match (map-get? community-members member)
    member-data
      (ok (map-set community-members member
        (merge member-data {
          social-capital: (+ (get social-capital member-data) points),
          recognition-points: (+ (get recognition-points member-data) points)
        })
      ))
    err-not-found
  )
)

;; Public Functions
(define-public (register-community-member)
  (let (
    (member-exists (is-some (map-get? community-members tx-sender)))
  )
    (asserts! (not member-exists) err-already-exists)
    (ok (map-set community-members tx-sender {
      social-capital: u0,
      contributions: u0,
      projects-participated: u0,
      milestones-achieved: u0,
      recognition-points: u0,
      active: true,
      joined-at: stacks-block-height
    }))
  )
)

(define-public (create-milestone (title (string-ascii 100)) (description (string-utf8 500)) (criteria (string-utf8 300)) (reward-points uint) (category (string-ascii 30)))
  (let (
    (milestone-id (+ (var-get milestone-counter) u1))
  )
    (asserts! (> reward-points u0) err-invalid-input)
    (map-set milestones milestone-id {
      title: title,
      description: description,
      criteria: criteria,
      reward-points: reward-points,
      category: category,
      active: true,
      created-by: tx-sender,
      created-at: stacks-block-height
    })
    (var-set milestone-counter milestone-id)
    (ok milestone-id)
  )
)

(define-public (achieve-milestone (milestone-id uint))
  (let (
    (milestone (unwrap! (map-get? milestones milestone-id) err-not-found))
    (member (unwrap! (map-get? community-members tx-sender) err-not-found))
  )
    (asserts! (get active milestone) err-invalid-input)
    (asserts! (is-none (map-get? member-milestones { member: tx-sender, milestone-id: milestone-id })) err-already-exists)
    (map-set member-milestones { member: tx-sender, milestone-id: milestone-id } {
      achieved: true,
      achieved-at: stacks-block-height,
      verified-by: none
    })
    (map-set community-members tx-sender
      (merge member {
        milestones-achieved: (+ (get milestones-achieved member) u1),
        social-capital: (+ (get social-capital member) (get reward-points milestone))
      })
    )
    (ok true)
  )
)

(define-public (create-community-project (title (string-ascii 100)) (description (string-utf8 500)) (category (string-ascii 30)) (total-hours-needed uint))
  (let (
    (project-id (+ (var-get project-counter) u1))
  )
    (asserts! (is-some (map-get? community-members tx-sender)) err-not-found)
    (asserts! (> total-hours-needed u0) err-invalid-input)
    (map-set community-projects project-id {
      organizer: tx-sender,
      title: title,
      description: description,
      category: category,
      total-hours-needed: total-hours-needed,
      hours-contributed: u0,
      participant-count: u0,
      status: "open",
      start-height: stacks-block-height,
      end-height: none
    })
    (var-set project-counter project-id)
    (ok project-id)
  )
)

(define-public (join-project (project-id uint))
  (let (
    (project (unwrap! (map-get? community-projects project-id) err-not-found))
    (member (unwrap! (map-get? community-members tx-sender) err-not-found))
  )
    (asserts! (is-eq (get status project) "open") err-project-closed)
    (asserts! (is-none (map-get? project-participants { project-id: project-id, participant: tx-sender })) err-already-joined)
    (map-set project-participants { project-id: project-id, participant: tx-sender } {
      hours-contributed: u0,
      joined-at: stacks-block-height,
      contributions: u0
    })
    (map-set community-projects project-id
      (merge project { participant-count: (+ (get participant-count project) u1) })
    )
    (map-set community-members tx-sender
      (merge member { projects-participated: (+ (get projects-participated member) u1) })
    )
    (ok true)
  )
)

(define-public (contribute-to-project (project-id uint) (hours uint))
  (let (
    (project (unwrap! (map-get? community-projects project-id) err-not-found))
    (participation (unwrap! (map-get? project-participants { project-id: project-id, participant: tx-sender }) err-not-participant))
    (member (unwrap! (map-get? community-members tx-sender) err-not-found))
  )
    (asserts! (is-eq (get status project) "open") err-project-closed)
    (asserts! (> hours u0) err-invalid-input)
    (map-set project-participants { project-id: project-id, participant: tx-sender }
      (merge participation {
        hours-contributed: (+ (get hours-contributed participation) hours),
        contributions: (+ (get contributions participation) u1)
      })
    )
    (map-set community-projects project-id
      (merge project { hours-contributed: (+ (get hours-contributed project) hours) })
    )
    (map-set community-members tx-sender
      (merge member { contributions: (+ (get contributions member) u1) })
    )
    (try! (award-social-capital tx-sender (* hours u2)))
    (ok true)
  )
)

(define-public (register-nonprofit (name (string-ascii 100)) (description (string-utf8 500)) (contact (string-ascii 100)) (category (string-ascii 30)) (partnership-type (string-ascii 50)))
  (let (
    (nonprofit-id (+ (var-get nonprofit-counter) u1))
  )
    (map-set nonprofits nonprofit-id {
      name: name,
      description: description,
      contact: contact,
      category: category,
      partnership-type: partnership-type,
      active: true,
      registered-by: tx-sender,
      registered-at: stacks-block-height
    })
    (var-set nonprofit-counter nonprofit-id)
    (ok nonprofit-id)
  )
)

(define-public (award-achievement (recipient principal) (title (string-ascii 100)) (description (string-utf8 300)) (achievement-type (string-ascii 30)) (points uint))
  (let (
    (achievement-id (+ (var-get achievement-counter) u1))
  )
    (asserts! (is-some (map-get? community-members recipient)) err-not-found)
    (map-set achievements achievement-id {
      recipient: recipient,
      title: title,
      description: description,
      achievement-type: achievement-type,
      points-awarded: points,
      awarded-by: tx-sender,
      awarded-at: stacks-block-height
    })
    (var-set achievement-counter achievement-id)
    (try! (award-social-capital recipient points))
    (ok achievement-id)
  )
)

(define-public (close-project (project-id uint))
  (let (
    (project (unwrap! (map-get? community-projects project-id) err-not-found))
  )
    (asserts! (is-eq tx-sender (get organizer project)) err-unauthorized)
    (asserts! (is-eq (get status project) "open") err-project-closed)
    (ok (map-set community-projects project-id
      (merge project {
        status: "completed",
        end-height: (some stacks-block-height)
      })
    ))
  )
)

;; Read-only Functions
(define-read-only (get-community-member (member principal))
  (ok (map-get? community-members member))
)

(define-read-only (get-milestone (milestone-id uint))
  (ok (map-get? milestones milestone-id))
)

(define-read-only (get-member-milestone (member principal) (milestone-id uint))
  (ok (map-get? member-milestones { member: member, milestone-id: milestone-id }))
)

(define-read-only (get-project (project-id uint))
  (ok (map-get? community-projects project-id))
)

(define-read-only (get-project-participation (project-id uint) (participant principal))
  (ok (map-get? project-participants { project-id: project-id, participant: participant }))
)

(define-read-only (get-nonprofit (nonprofit-id uint))
  (ok (map-get? nonprofits nonprofit-id))
)

(define-read-only (get-achievement (achievement-id uint))
  (ok (map-get? achievements achievement-id))
)

(define-read-only (get-social-capital (member principal))
  (match (map-get? community-members member)
    member-data (ok (some (get social-capital member-data)))
    (ok none)
  )
)

(define-read-only (get-milestone-counter)
  (ok (var-get milestone-counter))
)

(define-read-only (get-project-counter)
  (ok (var-get project-counter))
)

(define-read-only (get-nonprofit-counter)
  (ok (var-get nonprofit-counter))
)

(define-read-only (get-achievement-counter)
  (ok (var-get achievement-counter))
)

;; title: community-building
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

