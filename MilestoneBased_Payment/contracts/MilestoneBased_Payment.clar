;; Milestone-Based Escrow Payment System
;; Enables secure payments released upon milestone completion

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-input (err u103))
(define-constant err-already-exists (err u104))
(define-constant err-insufficient-funds (err u105))
(define-constant err-invalid-status (err u106))
(define-constant err-milestone-not-ready (err u107))
(define-constant err-already-approved (err u108))
(define-constant err-already-rejected (err u109))
(define-constant err-cannot-cancel (err u110))
(define-constant err-already-funded (err u111))
(define-constant err-not-funded (err u112))
(define-constant err-milestone-limit (err u113))
(define-constant err-dispute-exists (err u114))
(define-constant err-no-dispute (err u115))

;; Data Variables
(define-data-var project-id-nonce uint u0)
(define-data-var milestone-id-nonce uint u0)
(define-data-var dispute-id-nonce uint u0)
(define-data-var platform-fee-percentage uint u2) ;; 2% platform fee
(define-data-var max-milestones-per-project uint u20)

;; Project Status
(define-constant status-draft u1)
(define-constant status-active u2)
(define-constant status-completed u3)
(define-constant status-cancelled u4)
(define-constant status-disputed u5)

;; Milestone Status
(define-constant milestone-pending u1)
(define-constant milestone-submitted u2)
(define-constant milestone-approved u3)
(define-constant milestone-rejected u4)
(define-constant milestone-paid u5)

;; Dispute Status
(define-constant dispute-open u1)
(define-constant dispute-resolved-client u2)
(define-constant dispute-resolved-contractor u3)

;; Data Maps

;; Store project details
(define-map projects
  { project-id: uint }
  {
    client: principal,
    contractor: principal,
    title: (string-utf8 200),
    description: (string-utf8 1000),
    total-amount: uint,
    funded-amount: uint,
    released-amount: uint,
    milestone-count: uint,
    status: uint,
    created-timestamp: uint,
    arbiter: (optional principal)
  }
)

;; Store milestone details
(define-map milestones
  { milestone-id: uint }
  {
    project-id: uint,
    title: (string-utf8 200),
    description: (string-utf8 500),
    amount: uint,
    status: uint,
    submission-notes: (optional (string-utf8 500)),
    submitted-timestamp: (optional uint),
    approved-timestamp: (optional uint),
    paid-timestamp: (optional uint),
    order-index: uint
  }
)

;; Track milestones by project
(define-map project-milestones
  { project-id: uint, milestone-index: uint }
  { milestone-id: uint }
)

;; Store dispute details
(define-map disputes
  { dispute-id: uint }
  {
    project-id: uint,
    milestone-id: uint,
    raised-by: principal,
    reason: (string-utf8 500),
    status: uint,
    resolution: (optional (string-utf8 500)),
    created-timestamp: uint,
    resolved-timestamp: (optional uint)
  }
)

;; Track active disputes per project
(define-map project-disputes
  { project-id: uint }
  { dispute-id: uint, is-active: bool }
)

;; Track user projects
(define-map user-projects
  { user: principal, project-id: uint }
  { role: (string-ascii 20) } ;; "client" or "contractor"
)

;; Store escrow balances
(define-map escrow-balances
  { project-id: uint }
  { balance: uint }
)

;; Platform earnings
(define-data-var platform-earnings uint u0)

;; Timestamp counter (simulated timestamp)
(define-data-var timestamp-counter uint u0)

;; Helper function to get current timestamp
(define-private (get-timestamp)
  (let ((current (var-get timestamp-counter)))
    (var-set timestamp-counter (+ current u1))
    current
  )
)

;; Read-only functions

(define-read-only (get-project (project-id uint))
  (map-get? projects { project-id: project-id })
)

(define-read-only (get-milestone (milestone-id uint))
  (map-get? milestones { milestone-id: milestone-id })
)

(define-read-only (get-project-milestone (project-id uint) (milestone-index uint))
  (map-get? project-milestones { project-id: project-id, milestone-index: milestone-index })
)

(define-read-only (get-dispute (dispute-id uint))
  (map-get? disputes { dispute-id: dispute-id })
)

(define-read-only (get-escrow-balance (project-id uint))
  (default-to u0 (get balance (map-get? escrow-balances { project-id: project-id })))
)

(define-read-only (get-platform-fee-percentage)
  (var-get platform-fee-percentage)
)

(define-read-only (get-platform-earnings)
  (var-get platform-earnings)
)

(define-read-only (get-user-role (user principal) (project-id uint))
  (get role (map-get? user-projects { user: user, project-id: project-id }))
)

(define-read-only (has-active-dispute (project-id uint))
  (default-to false (get is-active (map-get? project-disputes { project-id: project-id })))
)

;; Calculate platform fee
(define-private (calculate-platform-fee (amount uint))
  (/ (* amount (var-get platform-fee-percentage)) u100)
)

;; Helper to validate project access
(define-private (is-project-participant (project-id uint) (user principal))
  (match (map-get? projects { project-id: project-id })
    project
      (or 
        (is-eq user (get client project))
        (is-eq user (get contractor project))
        (match (get arbiter project)
          arbiter-principal (is-eq user arbiter-principal)
          false
        )
      )
    false
  )
)

;; Public functions

;; Create a new project
(define-public (create-project
  (contractor principal)
  (title (string-utf8 200))
  (description (string-utf8 1000))
  (arbiter (optional principal)))
  (let
    (
      (new-project-id (+ (var-get project-id-nonce) u1))
      (timestamp (get-timestamp))
    )
    ;; Validate inputs
    (asserts! (> (len title) u0) err-invalid-input)
    (asserts! (not (is-eq tx-sender contractor)) err-invalid-input)
    
    ;; Create project
    (map-set projects
      { project-id: new-project-id }
      {
        client: tx-sender,
        contractor: contractor,
        title: title,
        description: description,
        total-amount: u0,
        funded-amount: u0,
        released-amount: u0,
        milestone-count: u0,
        status: status-draft,
        created-timestamp: timestamp,
        arbiter: arbiter
      }
    )
    
    ;; Track user relationships
    (map-set user-projects
      { user: tx-sender, project-id: new-project-id }
      { role: "client" }
    )
    
    (map-set user-projects
      { user: contractor, project-id: new-project-id }
      { role: "contractor" }
    )
    
    ;; Initialize escrow balance
    (map-set escrow-balances
      { project-id: new-project-id }
      { balance: u0 }
    )
    
    ;; Increment nonce
    (var-set project-id-nonce new-project-id)
    
    (ok new-project-id)
  )
)

;; Add milestone to project
(define-public (add-milestone
  (project-id uint)
  (title (string-utf8 200))
  (description (string-utf8 500))
  (amount uint))
  (let
    (
      (project (unwrap! (map-get? projects { project-id: project-id }) err-not-found))
      (new-milestone-id (+ (var-get milestone-id-nonce) u1))
      (current-count (get milestone-count project))
    )
    ;; Only client can add milestones
    (asserts! (is-eq tx-sender (get client project)) err-unauthorized)
    
    ;; Must be in draft status
    (asserts! (is-eq (get status project) status-draft) err-invalid-status)
    
    ;; Check milestone limit
    (asserts! (< current-count (var-get max-milestones-per-project)) err-milestone-limit)
    
    ;; Validate inputs
    (asserts! (> (len title) u0) err-invalid-input)
    (asserts! (> amount u0) err-invalid-input)
    
    ;; Create milestone
    (map-set milestones
      { milestone-id: new-milestone-id }
      {
        project-id: project-id,
        title: title,
        description: description,
        amount: amount,
        status: milestone-pending,
        submission-notes: none,
        submitted-timestamp: none,
        approved-timestamp: none,
        paid-timestamp: none,
        order-index: current-count
      }
    )
    
    ;; Link milestone to project
    (map-set project-milestones
      { project-id: project-id, milestone-index: current-count }
      { milestone-id: new-milestone-id }
    )
    
    ;; Update project
    (map-set projects
      { project-id: project-id }
      (merge project {
        milestone-count: (+ current-count u1),
        total-amount: (+ (get total-amount project) amount)
      })
    )
    
    ;; Increment nonce
    (var-set milestone-id-nonce new-milestone-id)
    
    (ok new-milestone-id)
  )
)

;; Activate project (requires funding)
(define-public (activate-project (project-id uint))
  (let
    (
      (project (unwrap! (map-get? projects { project-id: project-id }) err-not-found))
      (total-amount (get total-amount project))
      (platform-fee (calculate-platform-fee total-amount))
      (total-required (+ total-amount platform-fee))
    )
    ;; Only client can activate
    (asserts! (is-eq tx-sender (get client project)) err-unauthorized)
    
    ;; Must be in draft status
    (asserts! (is-eq (get status project) status-draft) err-invalid-status)
    
    ;; Must have at least one milestone
    (asserts! (> (get milestone-count project) u0) err-invalid-input)
    
    ;; Must not be already funded
    (asserts! (is-eq (get funded-amount project) u0) err-already-funded)
    
    ;; Transfer funds to escrow
    (try! (stx-transfer? total-required tx-sender (as-contract tx-sender)))
    
    ;; Update escrow balance
    (map-set escrow-balances
      { project-id: project-id }
      { balance: total-amount }
    )
    
    ;; Add platform fee to earnings
    (var-set platform-earnings (+ (var-get platform-earnings) platform-fee))
    
    ;; Update project status
    (map-set projects
      { project-id: project-id }
      (merge project {
        status: status-active,
        funded-amount: total-amount
      })
    )
    
    (ok true)
  )
)

;; Submit milestone completion
(define-public (submit-milestone
  (milestone-id uint)
  (notes (string-utf8 500)))
  (let
    (
      (milestone (unwrap! (map-get? milestones { milestone-id: milestone-id }) err-not-found))
      (project (unwrap! (map-get? projects { project-id: (get project-id milestone) }) err-not-found))
      (timestamp (get-timestamp))
    )
    ;; Only contractor can submit
    (asserts! (is-eq tx-sender (get contractor project)) err-unauthorized)
    
    ;; Project must be active
    (asserts! (is-eq (get status project) status-active) err-invalid-status)
    
    ;; Milestone must be pending
    (asserts! (is-eq (get status milestone) milestone-pending) err-invalid-status)
    
    ;; No active disputes
    (asserts! (not (has-active-dispute (get project-id milestone))) err-dispute-exists)
    
    ;; Update milestone
    (map-set milestones
      { milestone-id: milestone-id }
      (merge milestone {
        status: milestone-submitted,
        submission-notes: (some notes),
        submitted-timestamp: (some timestamp)
      })
    )
    
    (ok true)
  )
)

;; Approve milestone
(define-public (approve-milestone (milestone-id uint))
  (let
    (
      (milestone (unwrap! (map-get? milestones { milestone-id: milestone-id }) err-not-found))
      (project (unwrap! (map-get? projects { project-id: (get project-id milestone) }) err-not-found))
      (timestamp (get-timestamp))
    )
    ;; Only client can approve
    (asserts! (is-eq tx-sender (get client project)) err-unauthorized)
    
    ;; Milestone must be submitted
    (asserts! (is-eq (get status milestone) milestone-submitted) err-invalid-status)
    
    ;; Update milestone
    (map-set milestones
      { milestone-id: milestone-id }
      (merge milestone {
        status: milestone-approved,
        approved-timestamp: (some timestamp)
      })
    )
    
    (ok true)
  )
)

;; Reject milestone
(define-public (reject-milestone
  (milestone-id uint)
  (reason (string-utf8 500)))
  (let
    (
      (milestone (unwrap! (map-get? milestones { milestone-id: milestone-id }) err-not-found))
      (project (unwrap! (map-get? projects { project-id: (get project-id milestone) }) err-not-found))
    )
    ;; Only client can reject
    (asserts! (is-eq tx-sender (get client project)) err-unauthorized)
    
    ;; Milestone must be submitted
    (asserts! (is-eq (get status milestone) milestone-submitted) err-invalid-status)
    
    ;; Update milestone back to pending
    (map-set milestones
      { milestone-id: milestone-id }
      (merge milestone {
        status: milestone-pending,
        submission-notes: none,
        submitted-timestamp: none
      })
    )
    
    (ok true)
  )
)

;; Release payment for approved milestone
(define-public (release-payment (milestone-id uint))
  (let
    (
      (milestone (unwrap! (map-get? milestones { milestone-id: milestone-id }) err-not-found))
      (project-id (get project-id milestone))
      (project (unwrap! (map-get? projects { project-id: project-id }) err-not-found))
      (amount (get amount milestone))
      (current-balance (get-escrow-balance project-id))
      (timestamp (get-timestamp))
    )
    ;; Only client can release payment
    (asserts! (is-eq tx-sender (get client project)) err-unauthorized)
    
    ;; Milestone must be approved
    (asserts! (is-eq (get status milestone) milestone-approved) err-invalid-status)
    
    ;; Check escrow has sufficient funds
    (asserts! (>= current-balance amount) err-insufficient-funds)
    
    ;; Transfer payment to contractor
    (try! (as-contract (stx-transfer? amount tx-sender (get contractor project))))
    
    ;; Update escrow balance
    (map-set escrow-balances
      { project-id: project-id }
      { balance: (- current-balance amount) }
    )
    
    ;; Update milestone
    (map-set milestones
      { milestone-id: milestone-id }
      (merge milestone {
        status: milestone-paid,
        paid-timestamp: (some timestamp)
      })
    )
    
    ;; Update project
    (map-set projects
      { project-id: project-id }
      (merge project {
        released-amount: (+ (get released-amount project) amount)
      })
    )
    
    ;; Check if all milestones are complete
    (if (check-project-completion project-id)
      (map-set projects
        { project-id: project-id }
        (merge project { status: status-completed })
      )
      false
    )
    
    (ok amount)
  )
)

;; Helper to check if all milestones are paid
(define-private (check-project-completion (project-id uint))
  (match (map-get? projects { project-id: project-id })
    project
      (is-eq (get released-amount project) (get total-amount project))
    false
  )
)

;; Raise dispute
(define-public (raise-dispute
  (project-id uint)
  (milestone-id uint)
  (reason (string-utf8 500)))
  (let
    (
      (project (unwrap! (map-get? projects { project-id: project-id }) err-not-found))
      (milestone (unwrap! (map-get? milestones { milestone-id: milestone-id }) err-not-found))
      (new-dispute-id (+ (var-get dispute-id-nonce) u1))
      (timestamp (get-timestamp))
    )
    ;; Must be client or contractor
    (asserts! (or 
      (is-eq tx-sender (get client project))
      (is-eq tx-sender (get contractor project))
    ) err-unauthorized)
    
    ;; No existing active dispute
    (asserts! (not (has-active-dispute project-id)) err-dispute-exists)
    
    ;; Milestone must belong to project
    (asserts! (is-eq (get project-id milestone) project-id) err-invalid-input)
    
    ;; Create dispute
    (map-set disputes
      { dispute-id: new-dispute-id }
      {
        project-id: project-id,
        milestone-id: milestone-id,
        raised-by: tx-sender,
        reason: reason,
        status: dispute-open,
        resolution: none,
        created-timestamp: timestamp,
        resolved-timestamp: none
      }
    )
    
    ;; Mark project as disputed
    (map-set project-disputes
      { project-id: project-id }
      { dispute-id: new-dispute-id, is-active: true }
    )
    
    ;; Update project status
    (map-set projects
      { project-id: project-id }
      (merge project { status: status-disputed })
    )
    
    ;; Increment nonce
    (var-set dispute-id-nonce new-dispute-id)
    
    (ok new-dispute-id)
  )
)

;; Resolve dispute (arbiter only)
(define-public (resolve-dispute
  (dispute-id uint)
  (resolution (string-utf8 500))
  (favor-client bool))
  (let
    (
      (dispute (unwrap! (map-get? disputes { dispute-id: dispute-id }) err-not-found))
      (project (unwrap! (map-get? projects { project-id: (get project-id dispute) }) err-not-found))
      (timestamp (get-timestamp))
      (resolution-status (if favor-client dispute-resolved-client dispute-resolved-contractor))
    )
    ;; Must be arbiter
    (asserts! (match (get arbiter project)
      arbiter-principal (is-eq tx-sender arbiter-principal)
      false
    ) err-unauthorized)
    
    ;; Dispute must be open
    (asserts! (is-eq (get status dispute) dispute-open) err-invalid-status)
    
    ;; Update dispute
    (map-set disputes
      { dispute-id: dispute-id }
      (merge dispute {
        status: resolution-status,
        resolution: (some resolution),
        resolved-timestamp: (some timestamp)
      })
    )
    
    ;; Clear active dispute
    (map-set project-disputes
      { project-id: (get project-id dispute) }
      { dispute-id: dispute-id, is-active: false }
    )
    
    ;; Update project status back to active
    (map-set projects
      { project-id: (get project-id dispute) }
      (merge project { status: status-active })
    )
    
    (ok true)
  )
)

;; Cancel project (only if no milestones paid yet)
(define-public (cancel-project (project-id uint))
  (let
    (
      (project (unwrap! (map-get? projects { project-id: project-id }) err-not-found))
      (escrow-balance (get-escrow-balance project-id))
    )
    ;; Only client can cancel
    (asserts! (is-eq tx-sender (get client project)) err-unauthorized)
    
    ;; Can only cancel if no payments released
    (asserts! (is-eq (get released-amount project) u0) err-cannot-cancel)
    
    ;; Refund escrow to client
    (if (> escrow-balance u0)
      (try! (as-contract (stx-transfer? escrow-balance tx-sender (get client project))))
      true
    )
    
    ;; Clear escrow
    (map-set escrow-balances
      { project-id: project-id }
      { balance: u0 }
    )
    
    ;; Update project status
    (map-set projects
      { project-id: project-id }
      (merge project { status: status-cancelled })
    )
    
    (ok true)
  )
)

;; Update platform fee (owner only)
(define-public (update-platform-fee (new-fee-percentage uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-fee-percentage u10) err-invalid-input) ;; Max 10%
    (var-set platform-fee-percentage new-fee-percentage)
    (ok true)
  )
)

;; Withdraw platform earnings (owner only)
(define-public (withdraw-platform-earnings (amount uint))
  (let
    (
      (current-earnings (var-get platform-earnings))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= amount current-earnings) err-insufficient-funds)
    
    ;; Transfer earnings
    (try! (as-contract (stx-transfer? amount tx-sender contract-owner)))
    
    ;; Update earnings
    (var-set platform-earnings (- current-earnings amount))
    
    (ok amount)
  )
)