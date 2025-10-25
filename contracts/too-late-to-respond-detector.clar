;; title: too-late-to-respond-detector
;; version: 1.0.0
;; summary: Identifies messages that crossed into awkward territory 3 months ago
;; description: Tracks message timestamps, analyzes aging patterns, and flags messages
;;              beyond socially acceptable response windows with detailed analytics.

;; =====================================================
;; CONSTANTS
;; =====================================================

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-MESSAGE-NOT-FOUND (err u101))
(define-constant ERR-INVALID-TIMESTAMP (err u102))
(define-constant ERR-ALREADY-EXISTS (err u103))
(define-constant ERR-INVALID-STATUS (err u104))
(define-constant ERR-INVALID-PRIORITY (err u105))

;; Time thresholds in seconds (approximations)
(define-constant AWKWARD-THRESHOLD u7776000)   ;; ~90 days (3 months)
(define-constant WARNING-THRESHOLD u5184000)   ;; ~60 days (2 months)
(define-constant RECENT-THRESHOLD u2592000)    ;; ~30 days (1 month)

;; Message status constants
(define-constant STATUS-PENDING u1)
(define-constant STATUS-AWKWARD u2)
(define-constant STATUS-WARNING u3)
(define-constant STATUS-RECENT u4)
(define-constant STATUS-RESPONDED u5)
(define-constant STATUS-ARCHIVED u6)

;; Priority levels
(define-constant PRIORITY-CRITICAL u5)
(define-constant PRIORITY-HIGH u4)
(define-constant PRIORITY-MEDIUM u3)
(define-constant PRIORITY-LOW u2)
(define-constant PRIORITY-NONE u1)

;; Contract owner
(define-constant CONTRACT-OWNER tx-sender)

;; =====================================================
;; DATA VARIABLES
;; =====================================================

(define-data-var message-counter uint u0)
(define-data-var total-awkward-messages uint u0)
(define-data-var total-analyzed-messages uint u0)
(define-data-var analysis-enabled bool true)

;; =====================================================
;; DATA MAPS
;; =====================================================

;; Main message storage
(define-map messages
  { message-id: uint }
  {
    sender: principal,
    owner: principal,
    received-at: uint,
    analyzed-at: uint,
    status: uint,
    priority: uint,
    response-window: uint,
    metadata: (string-ascii 256)
  }
)

;; User message indices for quick lookup
(define-map user-messages
  { owner: principal, index: uint }
  { message-id: uint }
)

(define-map user-message-count
  { owner: principal }
  { count: uint }
)

;; Analytics by status
(define-map status-analytics
  { owner: principal, status: uint }
  { count: uint, last-updated: uint }
)

;; Priority analytics
(define-map priority-analytics
  { owner: principal, priority: uint }
  { count: uint }
)

;; Sender tracking
(define-map sender-statistics
  { owner: principal, sender: principal }
  { 
    total-messages: uint,
    awkward-count: uint,
    last-message-time: uint
  }
)

;; =====================================================
;; PRIVATE FUNCTIONS
;; =====================================================

(define-private (calculate-age (received-at uint) (current-time uint))
  (if (>= current-time received-at)
    (- current-time received-at)
    u0
  )
)

(define-private (determine-status (age uint))
  (if (>= age AWKWARD-THRESHOLD)
    STATUS-AWKWARD
    (if (>= age WARNING-THRESHOLD)
      STATUS-WARNING
      (if (>= age RECENT-THRESHOLD)
        STATUS-PENDING
        STATUS-RECENT
      )
    )
  )
)

(define-private (calculate-priority (age uint) (status uint))
  (if (is-eq status STATUS-AWKWARD)
    PRIORITY-CRITICAL
    (if (is-eq status STATUS-WARNING)
      (if (>= age u6480000) ;; ~75 days
        PRIORITY-HIGH
        PRIORITY-MEDIUM
      )
      (if (is-eq status STATUS-PENDING)
        PRIORITY-LOW
        PRIORITY-NONE
      )
    )
  )
)

(define-private (increment-counter)
  (let ((current (var-get message-counter)))
    (var-set message-counter (+ current u1))
    current
  )
)

(define-private (update-status-analytics (owner principal) (status uint))
  (let (
    (current-data (default-to 
      { count: u0, last-updated: u0 }
      (map-get? status-analytics { owner: owner, status: status })
    ))
  )
    (map-set status-analytics
      { owner: owner, status: status }
      { 
        count: (+ (get count current-data) u1),
        last-updated: stacks-block-height
      }
    )
  )
)

(define-private (update-priority-analytics (owner principal) (priority uint))
  (let (
    (current-data (default-to 
      { count: u0 }
      (map-get? priority-analytics { owner: owner, priority: priority })
    ))
  )
    (map-set priority-analytics
      { owner: owner, priority: priority }
      { count: (+ (get count current-data) u1) }
    )
  )
)

;; =====================================================
;; PUBLIC FUNCTIONS
;; =====================================================

;; Register a new message for analysis
(define-public (register-message (sender principal) (received-at uint) (metadata (string-ascii 256)))
  (let (
    (message-id (increment-counter))
    (owner tx-sender)
    (current-time stacks-block-height)
    (age (calculate-age received-at current-time))
    (status (determine-status age))
    (priority (calculate-priority age status))
    (user-count (default-to { count: u0 } (map-get? user-message-count { owner: owner })))
  )
    (asserts! (var-get analysis-enabled) ERR-NOT-AUTHORIZED)
    (asserts! (<= received-at current-time) ERR-INVALID-TIMESTAMP)
    
    ;; Store message
    (map-set messages
      { message-id: message-id }
      {
        sender: sender,
        owner: owner,
        received-at: received-at,
        analyzed-at: current-time,
        status: status,
        priority: priority,
        response-window: AWKWARD-THRESHOLD,
        metadata: metadata
      }
    )
    
    ;; Update user indices
    (map-set user-messages
      { owner: owner, index: (get count user-count) }
      { message-id: message-id }
    )
    
    (map-set user-message-count
      { owner: owner }
      { count: (+ (get count user-count) u1) }
    )
    
    ;; Update analytics
    (update-status-analytics owner status)
    (update-priority-analytics owner priority)
    (var-set total-analyzed-messages (+ (var-get total-analyzed-messages) u1))
    
    (if (is-eq status STATUS-AWKWARD)
      (var-set total-awkward-messages (+ (var-get total-awkward-messages) u1))
      true
    )
    
    ;; Update sender statistics
    (let (
      (sender-stats (default-to
        { total-messages: u0, awkward-count: u0, last-message-time: u0 }
        (map-get? sender-statistics { owner: owner, sender: sender })
      ))
    )
      (map-set sender-statistics
        { owner: owner, sender: sender }
        {
          total-messages: (+ (get total-messages sender-stats) u1),
          awkward-count: (if (is-eq status STATUS-AWKWARD) 
            (+ (get awkward-count sender-stats) u1)
            (get awkward-count sender-stats)
          ),
          last-message-time: received-at
        }
      )
    )
    
    (ok message-id)
  )
)

;; Update message status manually
(define-public (update-message-status (message-id uint) (new-status uint))
  (let (
    (message (unwrap! (map-get? messages { message-id: message-id }) ERR-MESSAGE-NOT-FOUND))
  )
    (asserts! (is-eq tx-sender (get owner message)) ERR-NOT-AUTHORIZED)
    (asserts! (<= new-status STATUS-ARCHIVED) ERR-INVALID-STATUS)
    
    (map-set messages
      { message-id: message-id }
      (merge message { status: new-status })
    )
    (ok true)
  )
)

;; Mark message as responded
(define-public (mark-responded (message-id uint))
  (update-message-status message-id STATUS-RESPONDED)
)

;; Archive a message
(define-public (archive-message (message-id uint))
  (update-message-status message-id STATUS-ARCHIVED)
)

;; Batch analyze multiple messages
(define-public (batch-register (messages-data (list 10 { sender: principal, received-at: uint, metadata: (string-ascii 256) })))
  (begin
    (asserts! (var-get analysis-enabled) ERR-NOT-AUTHORIZED)
    (ok (map register-message-helper messages-data))
  )
)

(define-private (register-message-helper (data { sender: principal, received-at: uint, metadata: (string-ascii 256) }))
  (register-message (get sender data) (get received-at data) (get metadata data))
)

;; Toggle analysis system
(define-public (toggle-analysis (enabled bool))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (var-set analysis-enabled enabled)
    (ok true)
  )
)

;; =====================================================
;; READ-ONLY FUNCTIONS
;; =====================================================

;; Get message details
(define-read-only (get-message (message-id uint))
  (map-get? messages { message-id: message-id })
)

;; Check if message is too late to respond
(define-read-only (is-too-late (message-id uint))
  (match (map-get? messages { message-id: message-id })
    message (ok (is-eq (get status message) STATUS-AWKWARD))
    ERR-MESSAGE-NOT-FOUND
  )
)

;; Get user's message count
(define-read-only (get-user-message-count (owner principal))
  (default-to { count: u0 } (map-get? user-message-count { owner: owner }))
)

;; Get status analytics for user
(define-read-only (get-status-analytics (owner principal) (status uint))
  (map-get? status-analytics { owner: owner, status: status })
)

;; Get priority analytics
(define-read-only (get-priority-analytics (owner principal) (priority uint))
  (map-get? priority-analytics { owner: owner, priority: priority })
)

;; Get sender statistics
(define-read-only (get-sender-stats (owner principal) (sender principal))
  (map-get? sender-statistics { owner: owner, sender: sender })
)

;; Get global statistics
(define-read-only (get-global-stats)
  (ok {
    total-messages: (var-get total-analyzed-messages),
    total-awkward: (var-get total-awkward-messages),
    analysis-enabled: (var-get analysis-enabled)
  })
)

;; Get user message by index
(define-read-only (get-user-message-by-index (owner principal) (index uint))
  (match (map-get? user-messages { owner: owner, index: index })
    user-msg (get-message (get message-id user-msg))
    none
  )
)

;; Calculate current age of message
(define-read-only (get-message-age (message-id uint))
  (match (map-get? messages { message-id: message-id })
    message (ok (calculate-age (get received-at message) stacks-block-height))
    ERR-MESSAGE-NOT-FOUND
  )
)
