;; title: deprecation-time-traveler
;; version: 1.0.0
;; summary: Marks APIs as deprecated before they're even implemented
;; description: A smart contract for managing proactive deprecation schedules,
;;              allowing teams to plan API lifecycle before implementation begins.

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-already-exists (err u202))
(define-constant err-unauthorized (err u203))
(define-constant err-invalid-input (err u204))
(define-constant err-invalid-date (err u205))
(define-constant err-already-deprecated (err u206))
(define-constant err-cannot-vote-own (err u207))
(define-constant err-already-voted (err u208))

;; Data Variables
(define-data-var api-counter uint u0)
(define-data-var migration-counter uint u0)

;; Data Maps
(define-map api-definitions
  { api-id: uint }
  {
    name: (string-ascii 100),
    description: (string-utf8 500),
    version: (string-ascii 20),
    owner: principal,
    created-at: uint,
    deprecation-date: uint,
    removal-date: uint,
    status: (string-ascii 20),
    vote-count: uint
  }
)

(define-map deprecation-notices
  { api-id: uint }
  {
    reason: (string-utf8 300),
    alternative: (string-ascii 100),
    impact-level: (string-ascii 20),
    announced-by: principal,
    announced-at: uint
  }
)

(define-map migration-paths
  { api-id: uint, migration-id: uint }
  {
    from-version: (string-ascii 20),
    to-version: (string-ascii 20),
    instructions: (string-utf8 500),
    complexity: (string-ascii 20),
    created-by: principal,
    created-at: uint
  }
)

(define-map deprecation-votes
  { api-id: uint, voter: principal }
  { 
    supports: bool, 
    voted-at: uint,
    comment: (string-ascii 200)
  }
)

(define-map api-dependencies
  { parent-api: uint, child-api: uint }
  { 
    relationship: (string-ascii 50),
    added-by: principal,
    added-at: uint
  }
)

(define-map api-maintainers
  { api-id: uint, maintainer: principal }
  { 
    role: (string-ascii 20),
    granted-by: principal,
    granted-at: uint
  }
)

;; Public Functions

;; Register a new API (potentially before implementation)
(define-public (register-api (name (string-ascii 100))
                             (description (string-utf8 500))
                             (version (string-ascii 20))
                             (planned-deprecation uint)
                             (planned-removal uint))
  (let
    (
      (new-id (+ (var-get api-counter) u1))
      (current-block stacks-block-height)
    )
    (asserts! (> (len name) u0) err-invalid-input)
    (asserts! (> (len description) u0) err-invalid-input)
    (asserts! (> (len version) u0) err-invalid-input)
    (asserts! (> planned-deprecation current-block) err-invalid-date)
    (asserts! (> planned-removal planned-deprecation) err-invalid-date)
    
    (map-set api-definitions
      { api-id: new-id }
      {
        name: name,
        description: description,
        version: version,
        owner: tx-sender,
        created-at: current-block,
        deprecation-date: planned-deprecation,
        removal-date: planned-removal,
        status: "planned",
        vote-count: u0
      }
    )
    
    (var-set api-counter new-id)
    (ok new-id)
  )
)

;; Create deprecation notice
(define-public (create-deprecation-notice (api-id uint)
                                         (reason (string-utf8 300))
                                         (alternative (string-ascii 100))
                                         (impact-level (string-ascii 20)))
  (let
    (
      (api (unwrap! (map-get? api-definitions { api-id: api-id }) err-not-found))
      (current-block stacks-block-height)
    )
    (asserts! (or (is-eq tx-sender (get owner api))
                  (is-maintainer tx-sender api-id))
              err-unauthorized)
    (asserts! (> (len reason) u0) err-invalid-input)
    (asserts! (is-none (map-get? deprecation-notices { api-id: api-id }))
              err-already-exists)
    
    (map-set deprecation-notices
      { api-id: api-id }
      {
        reason: reason,
        alternative: alternative,
        impact-level: impact-level,
        announced-by: tx-sender,
        announced-at: current-block
      }
    )
    
    ;; Update API status
    (map-set api-definitions
      { api-id: api-id }
      (merge api { status: "deprecated" })
    )
    
    (ok true)
  )
)

;; Add migration path documentation
(define-public (add-migration-path (api-id uint)
                                   (from-version (string-ascii 20))
                                   (to-version (string-ascii 20))
                                   (instructions (string-utf8 500))
                                   (complexity (string-ascii 20)))
  (let
    (
      (api (unwrap! (map-get? api-definitions { api-id: api-id }) err-not-found))
      (new-migration-id (+ (var-get migration-counter) u1))
      (current-block stacks-block-height)
    )
    (asserts! (or (is-eq tx-sender (get owner api))
                  (is-maintainer tx-sender api-id))
              err-unauthorized)
    (asserts! (> (len instructions) u0) err-invalid-input)
    
    (map-set migration-paths
      { api-id: api-id, migration-id: new-migration-id }
      {
        from-version: from-version,
        to-version: to-version,
        instructions: instructions,
        complexity: complexity,
        created-by: tx-sender,
        created-at: current-block
      }
    )
    
    (var-set migration-counter new-migration-id)
    (ok new-migration-id)
  )
)

;; Vote on deprecation decision
(define-public (vote-deprecation (api-id uint) 
                                (supports bool)
                                (comment (string-ascii 200)))
  (let
    (
      (api (unwrap! (map-get? api-definitions { api-id: api-id }) err-not-found))
      (current-block stacks-block-height)
    )
    (asserts! (not (is-eq tx-sender (get owner api))) err-cannot-vote-own)
    (asserts! (is-none (map-get? deprecation-votes { api-id: api-id, voter: tx-sender }))
              err-already-voted)
    
    (map-set deprecation-votes
      { api-id: api-id, voter: tx-sender }
      { 
        supports: supports,
        voted-at: current-block,
        comment: comment
      }
    )
    
    (if supports
      (map-set api-definitions
        { api-id: api-id }
        (merge api { vote-count: (+ (get vote-count api) u1) })
      )
      true
    )
    
    (ok true)
  )
)

;; Update deprecation timeline
(define-public (update-timeline (api-id uint)
                               (new-deprecation-date uint)
                               (new-removal-date uint))
  (let
    (
      (api (unwrap! (map-get? api-definitions { api-id: api-id }) err-not-found))
      (current-block stacks-block-height)
    )
    (asserts! (is-eq tx-sender (get owner api)) err-unauthorized)
    (asserts! (> new-deprecation-date current-block) err-invalid-date)
    (asserts! (> new-removal-date new-deprecation-date) err-invalid-date)
    
    (map-set api-definitions
      { api-id: api-id }
      (merge api {
        deprecation-date: new-deprecation-date,
        removal-date: new-removal-date
      })
    )
    
    (ok true)
  )
)

;; Add API dependency relationship
(define-public (add-dependency (parent-api uint)
                              (child-api uint)
                              (relationship (string-ascii 50)))
  (let
    (
      (parent (unwrap! (map-get? api-definitions { api-id: parent-api }) err-not-found))
      (child (unwrap! (map-get? api-definitions { api-id: child-api }) err-not-found))
      (current-block stacks-block-height)
    )
    (asserts! (is-eq tx-sender (get owner parent)) err-unauthorized)
    (asserts! (> (len relationship) u0) err-invalid-input)
    
    (map-set api-dependencies
      { parent-api: parent-api, child-api: child-api }
      {
        relationship: relationship,
        added-by: tx-sender,
        added-at: current-block
      }
    )
    
    (ok true)
  )
)

;; Grant maintainer role
(define-public (add-maintainer (api-id uint)
                              (maintainer principal)
                              (role (string-ascii 20)))
  (let
    (
      (api (unwrap! (map-get? api-definitions { api-id: api-id }) err-not-found))
      (current-block stacks-block-height)
    )
    (asserts! (is-eq tx-sender (get owner api)) err-unauthorized)
    
    (map-set api-maintainers
      { api-id: api-id, maintainer: maintainer }
      {
        role: role,
        granted-by: tx-sender,
        granted-at: current-block
      }
    )
    
    (ok true)
  )
)

;; Update API status
(define-public (update-api-status (api-id uint) (new-status (string-ascii 20)))
  (let
    (
      (api (unwrap! (map-get? api-definitions { api-id: api-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get owner api)) err-unauthorized)
    (asserts! (> (len new-status) u0) err-invalid-input)
    
    (map-set api-definitions
      { api-id: api-id }
      (merge api { status: new-status })
    )
    
    (ok true)
  )
)

;; Read-Only Functions

;; Get API definition
(define-read-only (get-api (api-id uint))
  (ok (map-get? api-definitions { api-id: api-id }))
)

;; Get deprecation notice
(define-read-only (get-deprecation-notice (api-id uint))
  (ok (map-get? deprecation-notices { api-id: api-id }))
)

;; Get migration path
(define-read-only (get-migration-path (api-id uint) (migration-id uint))
  (ok (map-get? migration-paths { api-id: api-id, migration-id: migration-id }))
)

;; Get vote information
(define-read-only (get-vote (api-id uint) (voter principal))
  (ok (map-get? deprecation-votes { api-id: api-id, voter: voter }))
)

;; Get dependency information
(define-read-only (get-dependency (parent-api uint) (child-api uint))
  (ok (map-get? api-dependencies { parent-api: parent-api, child-api: child-api }))
)

;; Check if user is maintainer
(define-read-only (check-maintainer (api-id uint) (user principal))
  (ok (is-maintainer user api-id))
)

;; Get API counter
(define-read-only (get-api-counter)
  (ok (var-get api-counter))
)

;; Get migration counter
(define-read-only (get-migration-counter)
  (ok (var-get migration-counter))
)

;; Private Functions

;; Check if user is a maintainer
(define-private (is-maintainer (user principal) (api-id uint))
  (is-some (map-get? api-maintainers { api-id: api-id, maintainer: user }))
)

