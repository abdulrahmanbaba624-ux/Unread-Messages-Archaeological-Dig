;; title: strategic-seen-receipt-disabler
;; version: 1.0.0
;; summary: Prevents evidence of your digital avoidance habits
;; description: Manages read receipt visibility strategically, implements time-delayed
;;              confirmations, and provides granular control over message read status.

;; =====================================================
;; CONSTANTS
;; =====================================================

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-RECEIPT-NOT-FOUND (err u201))
(define-constant ERR-INVALID-DELAY (err u202))
(define-constant ERR-POLICY-NOT-FOUND (err u203))
(define-constant ERR-ALREADY-REVEALED (err u204))
(define-constant ERR-INVALID-MODE (err u205))
(define-constant ERR-MESSAGE-NOT-FOUND (err u206))

;; Read receipt modes
(define-constant MODE-ALWAYS-HIDE u1)
(define-constant MODE-ALWAYS-SHOW u2)
(define-constant MODE-DELAYED u3)
(define-constant MODE-STRATEGIC u4)
(define-constant MODE-SENDER-SPECIFIC u5)

;; Receipt status
(define-constant STATUS-HIDDEN u1)
(define-constant STATUS-PENDING u2)
(define-constant STATUS-REVEALED u3)
(define-constant STATUS-DELAYED u4)

;; Default delays (in blocks)
(define-constant DEFAULT-SHORT-DELAY u144)      ;; ~24 hours
(define-constant DEFAULT-MEDIUM-DELAY u432)     ;; ~3 days
(define-constant DEFAULT-LONG-DELAY u1008)      ;; ~1 week

;; Contract owner
(define-constant CONTRACT-OWNER tx-sender)

;; =====================================================
;; DATA VARIABLES
;; =====================================================

(define-data-var receipt-counter uint u0)
(define-data-var total-hidden-receipts uint u0)
(define-data-var total-revealed-receipts uint u0)
(define-data-var global-default-mode uint MODE-STRATEGIC)

;; =====================================================
;; DATA MAPS
;; =====================================================

;; Read receipt storage
(define-map read-receipts
  { receipt-id: uint }
  {
    message-id: (string-ascii 128),
    reader: principal,
    sender: principal,
    read-at: uint,
    reveal-at: uint,
    status: uint,
    mode: uint,
    manually-controlled: bool
  }
)

;; User global preferences
(define-map user-preferences
  { user: principal }
  {
    default-mode: uint,
    default-delay: uint,
    auto-reveal-enabled: bool,
    stealth-mode: bool
  }
)

;; Per-sender policies
(define-map sender-policies
  { reader: principal, sender: principal }
  {
    mode: uint,
    custom-delay: uint,
    always-hide: bool,
    trust-level: uint
  }
)

;; Message-specific overrides
(define-map message-overrides
  { reader: principal, message-id: (string-ascii 128) }
  {
    receipt-id: uint,
    override-mode: uint,
    override-delay: uint
  }
)

;; Delayed reveal queue
(define-map reveal-queue
  { reader: principal, queue-index: uint }
  { receipt-id: uint }
)

(define-map reveal-queue-count
  { reader: principal }
  { count: uint }
)

;; Analytics
(define-map user-analytics
  { user: principal }
  {
    total-receipts: uint,
    hidden-count: uint,
    revealed-count: uint,
    delayed-count: uint,
    average-delay: uint
  }
)

;; Sender interaction tracking
(define-map sender-interactions
  { reader: principal, sender: principal }
  {
    total-messages: uint,
    hidden-receipts: uint,
    average-reveal-time: uint,
    last-interaction: uint
  }
)

;; =====================================================
;; PRIVATE FUNCTIONS
;; =====================================================

(define-private (increment-receipt-counter)
  (let ((current (var-get receipt-counter)))
    (var-set receipt-counter (+ current u1))
    current
  )
)

(define-private (calculate-reveal-time (read-at uint) (delay uint))
  (+ read-at delay)
)

(define-private (get-effective-mode (reader principal) (sender principal))
  (match (map-get? sender-policies { reader: reader, sender: sender })
    policy (get mode policy)
    (match (map-get? user-preferences { user: reader })
      prefs (get default-mode prefs)
      (var-get global-default-mode)
    )
  )
)

(define-private (get-effective-delay (reader principal) (sender principal))
  (match (map-get? sender-policies { reader: reader, sender: sender })
    policy (get custom-delay policy)
    (match (map-get? user-preferences { user: reader })
      prefs (get default-delay prefs)
      DEFAULT-MEDIUM-DELAY
    )
  )
)

(define-private (should-hide-receipt (reader principal) (sender principal))
  (match (map-get? sender-policies { reader: reader, sender: sender })
    policy (get always-hide policy)
    false
  )
)

(define-private (update-user-analytics (reader principal) (status uint))
  (let (
    (current (default-to
      { total-receipts: u0, hidden-count: u0, revealed-count: u0, delayed-count: u0, average-delay: u0 }
      (map-get? user-analytics { user: reader })
    ))
  )
    (map-set user-analytics
      { user: reader }
      {
        total-receipts: (+ (get total-receipts current) u1),
        hidden-count: (if (is-eq status STATUS-HIDDEN)
          (+ (get hidden-count current) u1)
          (get hidden-count current)
        ),
        revealed-count: (if (is-eq status STATUS-REVEALED)
          (+ (get revealed-count current) u1)
          (get revealed-count current)
        ),
        delayed-count: (if (is-eq status STATUS-DELAYED)
          (+ (get delayed-count current) u1)
          (get delayed-count current)
        ),
        average-delay: (get average-delay current)
      }
    )
  )
)

(define-private (update-sender-interactions (reader principal) (sender principal) (reveal-time uint))
  (let (
    (current (default-to
      { total-messages: u0, hidden-receipts: u0, average-reveal-time: u0, last-interaction: u0 }
      (map-get? sender-interactions { reader: reader, sender: sender })
    ))
  )
    (map-set sender-interactions
      { reader: reader, sender: sender }
      {
        total-messages: (+ (get total-messages current) u1),
        hidden-receipts: (+ (get hidden-receipts current) u1),
        average-reveal-time: reveal-time,
        last-interaction: stacks-block-height
      }
    )
  )
)

;; =====================================================
;; PUBLIC FUNCTIONS
;; =====================================================

;; Register a read receipt with strategic control
(define-public (register-read-receipt (message-id (string-ascii 128)) (sender principal))
  (let (
    (receipt-id (increment-receipt-counter))
    (reader tx-sender)
    (read-at stacks-block-height)
    (should-hide (should-hide-receipt reader sender))
    (mode (get-effective-mode reader sender))
    (delay (get-effective-delay reader sender))
    (reveal-at (calculate-reveal-time read-at delay))
    (status (if should-hide
      STATUS-HIDDEN
      (if (is-eq mode MODE-DELAYED)
        STATUS-DELAYED
        (if (is-eq mode MODE-ALWAYS-HIDE)
          STATUS-HIDDEN
          STATUS-PENDING
        )
      )
    ))
  )
    ;; Store receipt
    (map-set read-receipts
      { receipt-id: receipt-id }
      {
        message-id: message-id,
        reader: reader,
        sender: sender,
        read-at: read-at,
        reveal-at: reveal-at,
        status: status,
        mode: mode,
        manually-controlled: false
      }
    )
    
    ;; Update analytics
    (update-user-analytics reader status)
    (update-sender-interactions reader sender reveal-at)
    
    ;; Update global counters
    (if (is-eq status STATUS-HIDDEN)
      (var-set total-hidden-receipts (+ (var-get total-hidden-receipts) u1))
      true
    )
    
    ;; Store message override reference
    (map-set message-overrides
      { reader: reader, message-id: message-id }
      {
        receipt-id: receipt-id,
        override-mode: mode,
        override-delay: delay
      }
    )
    
    (ok receipt-id)
  )
)

;; Manually reveal a read receipt
(define-public (reveal-receipt (receipt-id uint))
  (let (
    (receipt (unwrap! (map-get? read-receipts { receipt-id: receipt-id }) ERR-RECEIPT-NOT-FOUND))
  )
    (asserts! (is-eq tx-sender (get reader receipt)) ERR-NOT-AUTHORIZED)
    (asserts! (not (is-eq (get status receipt) STATUS-REVEALED)) ERR-ALREADY-REVEALED)
    
    (map-set read-receipts
      { receipt-id: receipt-id }
      (merge receipt { 
        status: STATUS-REVEALED,
        manually-controlled: true
      })
    )
    
    (var-set total-revealed-receipts (+ (var-get total-revealed-receipts) u1))
    (ok true)
  )
)

;; Set user preferences
(define-public (set-user-preferences (default-mode uint) (default-delay uint) (auto-reveal bool) (stealth bool))
  (begin
    (asserts! (<= default-mode MODE-SENDER-SPECIFIC) ERR-INVALID-MODE)
    (asserts! (> default-delay u0) ERR-INVALID-DELAY)
    
    (map-set user-preferences
      { user: tx-sender }
      {
        default-mode: default-mode,
        default-delay: default-delay,
        auto-reveal-enabled: auto-reveal,
        stealth-mode: stealth
      }
    )
    (ok true)
  )
)

;; Configure sender-specific policy
(define-public (set-sender-policy (sender principal) (mode uint) (custom-delay uint) (always-hide bool) (trust-level uint))
  (begin
    (asserts! (<= mode MODE-SENDER-SPECIFIC) ERR-INVALID-MODE)
    
    (map-set sender-policies
      { reader: tx-sender, sender: sender }
      {
        mode: mode,
        custom-delay: custom-delay,
        always-hide: always-hide,
        trust-level: trust-level
      }
    )
    (ok true)
  )
)

;; Batch reveal receipts
(define-public (batch-reveal (receipt-ids (list 20 uint)))
  (ok (map reveal-receipt-helper receipt-ids))
)

(define-private (reveal-receipt-helper (receipt-id uint))
  (reveal-receipt receipt-id)
)

;; Process delayed reveals (called by users to trigger pending reveals)
(define-public (process-delayed-reveals)
  (let (
    (reader tx-sender)
    (current-time stacks-block-height)
  )
    (ok true) ;; Implementation would iterate through pending receipts
  )
)

;; Hide receipt again (undo reveal)
(define-public (hide-receipt (receipt-id uint))
  (let (
    (receipt (unwrap! (map-get? read-receipts { receipt-id: receipt-id }) ERR-RECEIPT-NOT-FOUND))
  )
    (asserts! (is-eq tx-sender (get reader receipt)) ERR-NOT-AUTHORIZED)
    
    (map-set read-receipts
      { receipt-id: receipt-id }
      (merge receipt { 
        status: STATUS-HIDDEN,
        manually-controlled: true
      })
    )
    (ok true)
  )
)

;; Remove sender policy
(define-public (remove-sender-policy (sender principal))
  (begin
    (map-delete sender-policies { reader: tx-sender, sender: sender })
    (ok true)
  )
)

;; =====================================================
;; READ-ONLY FUNCTIONS
;; =====================================================

;; Get receipt details
(define-read-only (get-receipt (receipt-id uint))
  (map-get? read-receipts { receipt-id: receipt-id })
)

;; Check if receipt is hidden
(define-read-only (is-receipt-hidden (receipt-id uint))
  (match (map-get? read-receipts { receipt-id: receipt-id })
    receipt (ok (or 
      (is-eq (get status receipt) STATUS-HIDDEN)
      (is-eq (get status receipt) STATUS-DELAYED)
    ))
    ERR-RECEIPT-NOT-FOUND
  )
)

;; Get user preferences
(define-read-only (get-user-preferences (user principal))
  (map-get? user-preferences { user: user })
)

;; Get sender policy
(define-read-only (get-sender-policy (reader principal) (sender principal))
  (map-get? sender-policies { reader: reader, sender: sender })
)

;; Get receipt by message
(define-read-only (get-receipt-by-message (reader principal) (message-id (string-ascii 128)))
  (map-get? message-overrides { reader: reader, message-id: message-id })
)

;; Get user analytics
(define-read-only (get-user-analytics (user principal))
  (map-get? user-analytics { user: user })
)

;; Get sender interaction stats
(define-read-only (get-sender-interactions (reader principal) (sender principal))
  (map-get? sender-interactions { reader: reader, sender: sender })
)

;; Get global statistics
(define-read-only (get-global-stats)
  (ok {
    total-receipts: (var-get receipt-counter),
    total-hidden: (var-get total-hidden-receipts),
    total-revealed: (var-get total-revealed-receipts),
    default-mode: (var-get global-default-mode)
  })
)

;; Check if receipt should be revealed now
(define-read-only (should-reveal-now (receipt-id uint))
  (match (map-get? read-receipts { receipt-id: receipt-id })
    receipt (ok (and
      (is-eq (get status receipt) STATUS-DELAYED)
      (>= stacks-block-height (get reveal-at receipt))
    ))
    ERR-RECEIPT-NOT-FOUND
  )
)

;; Get effective settings for sender
(define-read-only (get-effective-settings (reader principal) (sender principal))
  (ok {
    mode: (get-effective-mode reader sender),
    delay: (get-effective-delay reader sender),
    should-hide: (should-hide-receipt reader sender)
  })
)
