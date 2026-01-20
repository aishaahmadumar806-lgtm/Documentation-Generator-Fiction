;; title: aspirational-readme-composer
;; version: 1.0.0
;; summary: Documents the product as it will be after three more sprints
;; description: A smart contract for creating and managing aspirational documentation
;;              that describes features and capabilities planned for future development.

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-invalid-input (err u104))
(define-constant err-cannot-vote-own (err u105))
(define-constant err-already-voted (err u106))

;; Data Variables
(define-data-var doc-counter uint u0)
(define-data-var version-counter uint u0)

;; Data Maps
(define-map documentation-entries
  { doc-id: uint }
  {
    title: (string-ascii 100),
    content: (string-utf8 500),
    author: principal,
    sprint-target: uint,
    created-at: uint,
    updated-at: uint,
    vote-count: uint,
    status: (string-ascii 20)
  }
)

(define-map documentation-versions
  { doc-id: uint, version: uint }
  {
    content: (string-utf8 500),
    updated-by: principal,
    updated-at: uint,
    change-notes: (string-ascii 200)
  }
)

(define-map documentation-votes
  { doc-id: uint, voter: principal }
  { vote-type: bool, voted-at: uint }
)

(define-map user-permissions
  { user: principal, doc-id: uint }
  { can-edit: bool, granted-by: principal, granted-at: uint }
)

(define-map documentation-tags
  { doc-id: uint, tag: (string-ascii 50) }
  { added-by: principal, added-at: uint }
)

;; Public Functions

;; Create a new aspirational documentation entry
(define-public (create-documentation (title (string-ascii 100)) 
                                    (content (string-utf8 500)) 
                                    (sprint-target uint))
  (let
    (
      (new-id (+ (var-get doc-counter) u1))
      (current-block stacks-block-height)
    )
    (asserts! (> (len title) u0) err-invalid-input)
    (asserts! (> (len content) u0) err-invalid-input)
    (asserts! (> sprint-target u0) err-invalid-input)
    
    (map-set documentation-entries
      { doc-id: new-id }
      {
        title: title,
        content: content,
        author: tx-sender,
        sprint-target: sprint-target,
        created-at: current-block,
        updated-at: current-block,
        vote-count: u0,
        status: "draft"
      }
    )
    
    (var-set doc-counter new-id)
    (ok new-id)
  )
)

;; Update documentation content and create a new version
(define-public (update-documentation (doc-id uint) 
                                     (new-content (string-utf8 500))
                                     (change-notes (string-ascii 200)))
  (let
    (
      (doc (unwrap! (map-get? documentation-entries { doc-id: doc-id }) err-not-found))
      (new-version (+ (var-get version-counter) u1))
      (current-block stacks-block-height)
    )
    (asserts! (> (len new-content) u0) err-invalid-input)
    (asserts! (or (is-eq tx-sender (get author doc)) 
                  (is-authorized tx-sender doc-id)) 
              err-unauthorized)
    
    ;; Store version history
    (map-set documentation-versions
      { doc-id: doc-id, version: new-version }
      {
        content: new-content,
        updated-by: tx-sender,
        updated-at: current-block,
        change-notes: change-notes
      }
    )
    
    ;; Update main entry
    (map-set documentation-entries
      { doc-id: doc-id }
      (merge doc { 
        content: new-content, 
        updated-at: current-block 
      })
    )
    
    (var-set version-counter new-version)
    (ok new-version)
  )
)

;; Vote on documentation accuracy/relevance
(define-public (vote-on-documentation (doc-id uint) (approve bool))
  (let
    (
      (doc (unwrap! (map-get? documentation-entries { doc-id: doc-id }) err-not-found))
      (current-block stacks-block-height)
    )
    (asserts! (not (is-eq tx-sender (get author doc))) err-cannot-vote-own)
    (asserts! (is-none (map-get? documentation-votes { doc-id: doc-id, voter: tx-sender })) 
              err-already-voted)
    
    (map-set documentation-votes
      { doc-id: doc-id, voter: tx-sender }
      { vote-type: approve, voted-at: current-block }
    )
    
    (if approve
      (map-set documentation-entries
        { doc-id: doc-id }
        (merge doc { vote-count: (+ (get vote-count doc) u1) })
      )
      true
    )
    
    (ok true)
  )
)

;; Grant edit permissions to another user
(define-public (grant-permission (doc-id uint) (user principal))
  (let
    (
      (doc (unwrap! (map-get? documentation-entries { doc-id: doc-id }) err-not-found))
      (current-block stacks-block-height)
    )
    (asserts! (is-eq tx-sender (get author doc)) err-unauthorized)
    
    (map-set user-permissions
      { user: user, doc-id: doc-id }
      { 
        can-edit: true, 
        granted-by: tx-sender, 
        granted-at: current-block 
      }
    )
    
    (ok true)
  )
)

;; Revoke edit permissions
(define-public (revoke-permission (doc-id uint) (user principal))
  (let
    (
      (doc (unwrap! (map-get? documentation-entries { doc-id: doc-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get author doc)) err-unauthorized)
    
    (map-delete user-permissions { user: user, doc-id: doc-id })
    (ok true)
  )
)

;; Update documentation status
(define-public (update-status (doc-id uint) (new-status (string-ascii 20)))
  (let
    (
      (doc (unwrap! (map-get? documentation-entries { doc-id: doc-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get author doc)) err-unauthorized)
    (asserts! (> (len new-status) u0) err-invalid-input)
    
    (map-set documentation-entries
      { doc-id: doc-id }
      (merge doc { status: new-status })
    )
    
    (ok true)
  )
)

;; Add tag to documentation
(define-public (add-tag (doc-id uint) (tag (string-ascii 50)))
  (let
    (
      (doc (unwrap! (map-get? documentation-entries { doc-id: doc-id }) err-not-found))
      (current-block stacks-block-height)
    )
    (asserts! (> (len tag) u0) err-invalid-input)
    (asserts! (is-none (map-get? documentation-tags { doc-id: doc-id, tag: tag })) 
              err-already-exists)
    
    (map-set documentation-tags
      { doc-id: doc-id, tag: tag }
      { added-by: tx-sender, added-at: current-block }
    )
    
    (ok true)
  )
)

;; Read-Only Functions

;; Get documentation entry by ID
(define-read-only (get-documentation (doc-id uint))
  (ok (map-get? documentation-entries { doc-id: doc-id }))
)

;; Get documentation version
(define-read-only (get-version (doc-id uint) (version uint))
  (ok (map-get? documentation-versions { doc-id: doc-id, version: version }))
)

;; Get vote information
(define-read-only (get-vote (doc-id uint) (voter principal))
  (ok (map-get? documentation-votes { doc-id: doc-id, voter: voter }))
)

;; Check if user has permission to edit
(define-read-only (has-permission (doc-id uint) (user principal))
  (ok (is-authorized user doc-id))
)

;; Get tag information
(define-read-only (get-tag-info (doc-id uint) (tag (string-ascii 50)))
  (ok (map-get? documentation-tags { doc-id: doc-id, tag: tag }))
)

;; Get current documentation counter
(define-read-only (get-doc-counter)
  (ok (var-get doc-counter))
)

;; Get current version counter
(define-read-only (get-version-counter)
  (ok (var-get version-counter))
)

;; Private Functions

;; Check if user is authorized to edit documentation
(define-private (is-authorized (user principal) (doc-id uint))
  (match (map-get? user-permissions { user: user, doc-id: doc-id })
    permission (get can-edit permission)
    false
  )
)

