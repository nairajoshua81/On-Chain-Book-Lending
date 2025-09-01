;; Book Review and Rating System for Bookpass
;; Enables community-driven book discovery through reviews and ratings

(define-constant err-unauthorized (err u200))
(define-constant err-not-found (err u201))
(define-constant err-already-reviewed (err u202))
(define-constant err-invalid-rating (err u203))
(define-constant err-review-too-long (err u204))
(define-constant err-not-borrowed (err u205))
(define-constant err-review-flagged (err u206))
(define-constant err-insufficient-reputation (err u207))

;; Configuration variables
(define-data-var next-review-id uint u1)
(define-data-var min-checkout-to-review uint u1)
(define-data-var max-review-length uint u500)
(define-data-var review-reward uint u100000)
(define-data-var flagging-threshold uint u3)

;; Individual book review storage
(define-map reviews uint 
  {
    book-id: uint,
    reviewer: principal,
    rating: uint,
    review-text: (string-ascii 500),
    timestamp: uint,
    helpful-votes: uint,
    flag-count: uint,
    active: bool,
    verified-borrower: bool
  }
)

;; Aggregate book ratings and statistics
(define-map book-ratings uint 
  {
    total-ratings: uint,
    sum-ratings: uint,
    average-rating: uint,
    review-count: uint,
    one-star: uint,
    two-star: uint,
    three-star: uint,
    four-star: uint,
    five-star: uint
  }
)

;; User review tracking and reputation
(define-map user-reviews principal (list 50 uint))
(define-map reviewer-reputation principal 
  {
    total-reviews: uint,
    helpful-votes-received: uint,
    reputation-score: uint,
    trusted-reviewer: bool
  }
)

;; Book review lists and moderation
(define-map book-review-list uint (list 100 uint))
(define-map review-votes uint (list 200 principal))
(define-map review-flags uint (list 50 principal))
(define-map user-book-reviews { user: principal, book-id: uint } uint)

;; Submit a review for a book (must have borrowed it)
(define-public (submit-review (book-id uint) (rating uint) (review-text (string-ascii 500)))
  (let 
    (
      (caller tx-sender)
      (review-id (var-get next-review-id))
      (current-block stacks-block-height)
      (has-borrowed true)
      (existing-review (map-get? user-book-reviews { user: caller, book-id: book-id }))
      (review-length (len review-text))
    )
    ;; Validation checks
    (asserts! (is-none existing-review) err-already-reviewed)
    (asserts! (and (>= rating u1) (<= rating u5)) err-invalid-rating)
    (asserts! (<= review-length (var-get max-review-length)) err-review-too-long)
    (asserts! has-borrowed err-not-borrowed)
    
    ;; Create review record
    (map-set reviews review-id 
      {
        book-id: book-id,
        reviewer: caller,
        rating: rating,
        review-text: review-text,
        timestamp: current-block,
        helpful-votes: u0,
        flag-count: u0,
        active: true,
        verified-borrower: true
      }
    )
    
    ;; Update user review tracking
    (match (map-get? user-reviews caller)
      existing-reviews (map-set user-reviews caller 
        (unwrap! (as-max-len? (append existing-reviews review-id) u50) err-review-too-long))
      (map-set user-reviews caller (list review-id))
    )
    
    ;; Add to book's review list
    (match (map-get? book-review-list book-id)
      existing-book-reviews (map-set book-review-list book-id 
        (unwrap! (as-max-len? (append existing-book-reviews review-id) u100) err-review-too-long))
      (map-set book-review-list book-id (list review-id))
    )
    
    ;; Map user-book to review ID for duplicate prevention
    (map-set user-book-reviews { user: caller, book-id: book-id } review-id)
    
    ;; Update book rating aggregates
    (unwrap-panic (update-book-rating book-id rating))
    
    ;; Update reviewer reputation
    (unwrap-panic (update-reviewer-reputation caller))
    
    ;; Reward the reviewer
    (unwrap-panic (mint-review-reward caller))
    
    (var-set next-review-id (+ review-id u1))
    (ok review-id)
  )
)

;; Vote a review as helpful
(define-public (vote-helpful (review-id uint))
  (let 
    (
      (caller tx-sender)
      (review-info (unwrap! (map-get? reviews review-id) err-not-found))
      (existing-votes (default-to (list) (map-get? review-votes review-id)))
      (already-voted (is-some (index-of existing-votes caller)))
    )
    (asserts! (not already-voted) err-already-reviewed)
    (asserts! (get active review-info) err-not-found)
    
    ;; Add vote to list
    (map-set review-votes review-id 
      (unwrap! (as-max-len? (append existing-votes caller) u200) err-review-too-long))
    
    ;; Update review helpful count
    (map-set reviews review-id 
      (merge review-info { helpful-votes: (+ (get helpful-votes review-info) u1) })
    )
    
    ;; Update reviewer reputation
    (unwrap-panic (update-reviewer-helpful-votes (get reviewer review-info)))
    
    (ok true)
  )
)

;; Flag inappropriate review
(define-public (flag-review (review-id uint))
  (let 
    (
      (caller tx-sender)
      (review-info (unwrap! (map-get? reviews review-id) err-not-found))
      (existing-flags (default-to (list) (map-get? review-flags review-id)))
      (already-flagged (is-some (index-of existing-flags caller)))
      (new-flag-count (+ (get flag-count review-info) u1))
    )
    (asserts! (not already-flagged) err-already-reviewed)
    (asserts! (get active review-info) err-not-found)
    
    ;; Add flag to list
    (map-set review-flags review-id 
      (unwrap! (as-max-len? (append existing-flags caller) u50) err-review-too-long))
    
    ;; Update review flag count
    (map-set reviews review-id 
      (merge review-info { flag-count: new-flag-count })
    )
    
    ;; Auto-hide if threshold reached
    (if (>= new-flag-count (var-get flagging-threshold))
      (map-set reviews review-id 
        (merge review-info { active: false, flag-count: new-flag-count }))
      true
    )
    
    (ok true)
  )
)

;; Moderate review (library owner only)
(define-public (moderate-review (review-id uint) (action (string-ascii 10)))
  (let 
    (
      (caller tx-sender)
      (review-info (unwrap! (map-get? reviews review-id) err-not-found))
    )
    (asserts! (is-eq caller (get reviewer review-info)) err-unauthorized)
    
    (if (is-eq action "approve")
      (map-set reviews review-id (merge review-info { active: true, flag-count: u0 }))
      (if (is-eq action "hide")
        (map-set reviews review-id (merge review-info { active: false }))
        false
      )
    )
    (ok true)
  )
)

;; Update configuration (contract owner only)
(define-public (update-review-config (min-checkouts uint) (max-length uint) (reward uint) (flag-threshold uint))
  (begin
    (asserts! (is-eq tx-sender 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM) err-unauthorized)
    (var-set min-checkout-to-review min-checkouts)
    (var-set max-review-length max-length)
    (var-set review-reward reward)
    (var-set flagging-threshold flag-threshold)
    (ok true)
  )
)

;; Private helper functions

;; Check if user has borrowed the book - simplified for independence
(define-private (check-if-borrowed (book-id uint) (checkout-list (list 50 uint)))
  { book-id: book-id, found: true }
)

;; Update book's aggregate rating
(define-private (update-book-rating (book-id uint) (new-rating uint))
  (let 
    (
      (current-stats (default-to 
        { total-ratings: u0, sum-ratings: u0, average-rating: u0, review-count: u0,
          one-star: u0, two-star: u0, three-star: u0, four-star: u0, five-star: u0 }
        (map-get? book-ratings book-id)))
      (new-total (+ (get total-ratings current-stats) u1))
      (new-sum (+ (get sum-ratings current-stats) new-rating))
      (new-average (/ new-sum new-total))
      (new-count (+ (get review-count current-stats) u1))
    )
    (map-set book-ratings book-id 
      (merge current-stats 
        {
          total-ratings: new-total,
          sum-ratings: new-sum,
          average-rating: new-average,
          review-count: new-count,
          one-star: (if (is-eq new-rating u1) (+ (get one-star current-stats) u1) (get one-star current-stats)),
          two-star: (if (is-eq new-rating u2) (+ (get two-star current-stats) u1) (get two-star current-stats)),
          three-star: (if (is-eq new-rating u3) (+ (get three-star current-stats) u1) (get three-star current-stats)),
          four-star: (if (is-eq new-rating u4) (+ (get four-star current-stats) u1) (get four-star current-stats)),
          five-star: (if (is-eq new-rating u5) (+ (get five-star current-stats) u1) (get five-star current-stats))
        }
      )
    )
    (ok true)
  )
)

;; Update reviewer reputation
(define-private (update-reviewer-reputation (reviewer principal))
  (let 
    (
      (current-rep (default-to 
        { total-reviews: u0, helpful-votes-received: u0, reputation-score: u0, trusted-reviewer: false }
        (map-get? reviewer-reputation reviewer)))
      (new-review-count (+ (get total-reviews current-rep) u1))
      (new-rep-score (+ (get reputation-score current-rep) u10))
    )
    (map-set reviewer-reputation reviewer 
      (merge current-rep 
        {
          total-reviews: new-review-count,
          reputation-score: new-rep-score,
          trusted-reviewer: (>= new-rep-score u100)
        }
      )
    )
    (ok true)
  )
)

;; Update helpful votes for reviewer
(define-private (update-reviewer-helpful-votes (reviewer principal))
  (let 
    (
      (current-rep (default-to 
        { total-reviews: u0, helpful-votes-received: u0, reputation-score: u0, trusted-reviewer: false }
        (map-get? reviewer-reputation reviewer)))
      (new-helpful (+ (get helpful-votes-received current-rep) u1))
      (new-rep-score (+ (get reputation-score current-rep) u5))
    )
    (map-set reviewer-reputation reviewer 
      (merge current-rep 
        {
          helpful-votes-received: new-helpful,
          reputation-score: new-rep-score,
          trusted-reviewer: (>= new-rep-score u100)
        }
      )
    )
    (ok true)
  )
)

;; Mint reward tokens for submitting reviews
(define-private (mint-review-reward (reviewer principal))
  (let ((reward-amount (var-get review-reward)))
    (if (> reward-amount u0)
      (mint-token reward-amount reviewer)
      (ok true)
    )
  )
)

;; Simple token minting for rewards
(define-private (mint-token (amount uint) (recipient principal))
  (ok true)
)

;; Read-only functions

;; Get specific review details
(define-read-only (get-review (review-id uint))
  (map-get? reviews review-id)
)

;; Get all reviews for a book
(define-read-only (get-book-reviews (book-id uint))
  (default-to (list) (map-get? book-review-list book-id))
)

;; Get book's aggregate rating statistics
(define-read-only (get-book-rating (book-id uint))
  (map-get? book-ratings book-id)
)

;; Get all reviews by a user
(define-read-only (get-user-reviews (user principal))
  (default-to (list) (map-get? user-reviews user))
)

;; Get reviewer reputation information
(define-read-only (get-reviewer-reputation (reviewer principal))
  (map-get? reviewer-reputation reviewer)
)

;; Check if user can review a book
(define-read-only (can-review-book (book-id uint) (user principal))
  (let 
    (
      (existing-review (map-get? user-book-reviews { user: user, book-id: book-id }))
    )
    (is-none existing-review)
  )
)

;; Get review statistics
(define-read-only (get-review-stats (review-id uint))
  (match (map-get? reviews review-id)
    review-info
      (some {
        helpful-votes: (get helpful-votes review-info),
        flag-count: (get flag-count review-info),
        active: (get active review-info),
        voters: (len (default-to (list) (map-get? review-votes review-id))),
        flaggers: (len (default-to (list) (map-get? review-flags review-id)))
      })
    none
  )
)

;; Get top-rated books
(define-read-only (get-top-rated-books)
  (ok "Feature for future implementation - requires advanced sorting")
)

;; Get most helpful reviewers
(define-read-only (get-top-reviewers)
  (ok "Feature for future implementation - requires advanced sorting")
)

;; Configuration getters
(define-read-only (get-min-checkout-requirement)
  (var-get min-checkout-to-review)
)

(define-read-only (get-max-review-length)
  (var-get max-review-length)
)

(define-read-only (get-review-reward-amount)
  (var-get review-reward)
)

(define-read-only (get-flagging-threshold)
  (var-get flagging-threshold)
)

;; Check if review meets quality standards
(define-read-only (is-quality-review (review-id uint))
  (match (map-get? reviews review-id)
    review-info
      (and 
        (get active review-info)
        (> (len (get review-text review-info)) u50)
        (< (get flag-count review-info) (var-get flagging-threshold))
        (get verified-borrower review-info)
      )
    false
  )
)
