(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-not-available (err u103))
(define-constant err-not-borrowed (err u104))
(define-constant err-late-return (err u105))
(define-constant err-unauthorized (err u106))
(define-constant err-invalid-amount (err u107))

(define-data-var next-book-id uint u1)
(define-data-var next-checkout-id uint u1)
(define-data-var lending-period uint u144)
(define-data-var late-fee uint u1000000)

(define-map libraries principal 
  {
    name: (string-ascii 50),
    active: bool,
    total-books: uint
  }
)

(define-map books uint 
  {
    title: (string-ascii 100),
    author: (string-ascii 50),
    isbn: (string-ascii 20),
    library: principal,
    available: bool,
    total-checkouts: uint
  }
)

(define-map checkouts uint 
  {
    book-id: uint,
    borrower: principal,
    library: principal,
    checkout-block: uint,
    due-block: uint,
    returned: bool,
    late-fee-paid: bool
  }
)

(define-map user-checkouts principal (list 50 uint))
(define-map library-books principal (list 100 uint))
(define-map book-checkout-history uint (list 20 uint))

(define-public (register-library (name (string-ascii 50)))
  (let ((caller tx-sender))
    (asserts! (is-none (map-get? libraries caller)) err-already-exists)
    (map-set libraries caller 
      {
        name: name,
        active: true,
        total-books: u0
      }
    )
    (ok true)
  )
)

(define-public (add-book (title (string-ascii 100)) (author (string-ascii 50)) (isbn (string-ascii 20)))
  (let 
    (
      (caller tx-sender)
      (book-id (var-get next-book-id))
      (library-info (unwrap! (map-get? libraries caller) err-not-found))
    )
    (asserts! (get active library-info) err-unauthorized)
    (map-set books book-id 
      {
        title: title,
        author: author,
        isbn: isbn,
        library: caller,
        available: true,
        total-checkouts: u0
      }
    )
    (map-set libraries caller 
      (merge library-info { total-books: (+ (get total-books library-info) u1) })
    )
    (match (map-get? library-books caller)
      existing-books (map-set library-books caller (unwrap! (as-max-len? (append existing-books book-id) u100) err-invalid-amount))
      (map-set library-books caller (list book-id))
    )
    (var-set next-book-id (+ book-id u1))
    (ok book-id)
  )
)

(define-public (checkout-book (book-id uint))
  (let 
    (
      (caller tx-sender)
      (checkout-id (var-get next-checkout-id))
      (book-info (unwrap! (map-get? books book-id) err-not-found))
      (current-block stacks-block-height)
      (due-block (+ current-block (var-get lending-period)))
    )
    (asserts! (get available book-info) err-not-available)
    (map-set books book-id 
      (merge book-info 
        { 
          available: false,
          total-checkouts: (+ (get total-checkouts book-info) u1)
        }
      )
    )
    (map-set checkouts checkout-id 
      {
        book-id: book-id,
        borrower: caller,
        library: (get library book-info),
        checkout-block: current-block,
        due-block: due-block,
        returned: false,
        late-fee-paid: false
      }
    )
    (match (map-get? user-checkouts caller)
      existing-checkouts (map-set user-checkouts caller (unwrap! (as-max-len? (append existing-checkouts checkout-id) u50) err-invalid-amount))
      (map-set user-checkouts caller (list checkout-id))
    )
    (match (map-get? book-checkout-history book-id)
      existing-history (map-set book-checkout-history book-id (unwrap! (as-max-len? (append existing-history checkout-id) u20) err-invalid-amount))
      (map-set book-checkout-history book-id (list checkout-id))
    )
    (var-set next-checkout-id (+ checkout-id u1))
    (ok checkout-id)
  )
)

(define-public (return-book (checkout-id uint))
  (let 
    (
      (caller tx-sender)
      (checkout-info (unwrap! (map-get? checkouts checkout-id) err-not-found))
      (book-info (unwrap! (map-get? books (get book-id checkout-info)) err-not-found))
      (current-block stacks-block-height)
      (is-late (> current-block (get due-block checkout-info)))
    )
    (asserts! (is-eq caller (get borrower checkout-info)) err-unauthorized)
    (asserts! (not (get returned checkout-info)) err-not-borrowed)
    (if is-late
      (asserts! (get late-fee-paid checkout-info) err-late-return)
      true
    )
    (map-set checkouts checkout-id 
      (merge checkout-info { returned: true })
    )
    (map-set books (get book-id checkout-info) 
      (merge book-info { available: true })
    )
    (ok true)
  )
)

(define-public (pay-late-fee (checkout-id uint))
  (let 
    (
      (caller tx-sender)
      (checkout-info (unwrap! (map-get? checkouts checkout-id) err-not-found))
      (fee-amount (var-get late-fee))
      (library-principal (get library checkout-info))
    )
    (asserts! (is-eq caller (get borrower checkout-info)) err-unauthorized)
    (asserts! (not (get returned checkout-info)) err-not-borrowed)
    (asserts! (> stacks-block-height (get due-block checkout-info)) err-unauthorized)
    (try! (stx-transfer? fee-amount caller library-principal))
    (map-set checkouts checkout-id 
      (merge checkout-info { late-fee-paid: true })
    )
    (ok true)
  )
)

(define-public (deactivate-library)
  (let 
    (
      (caller tx-sender)
      (library-info (unwrap! (map-get? libraries caller) err-not-found))
    )
    (map-set libraries caller 
      (merge library-info { active: false })
    )
    (ok true)
  )
)

(define-public (update-lending-period (new-period uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set lending-period new-period)
    (ok true)
  )
)

(define-public (update-late-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set late-fee new-fee)
    (ok true)
  )
)

(define-read-only (get-book (book-id uint))
  (map-get? books book-id)
)

(define-read-only (get-checkout (checkout-id uint))
  (map-get? checkouts checkout-id)
)

(define-read-only (get-library (library-principal principal))
  (map-get? libraries library-principal)
)

(define-read-only (get-user-checkouts (user principal))
  (default-to (list) (map-get? user-checkouts user))
)

(define-read-only (get-library-books (library principal))
  (default-to (list) (map-get? library-books library))
)

(define-read-only (get-book-history (book-id uint))
  (default-to (list) (map-get? book-checkout-history book-id))
)

(define-read-only (get-lending-period)
  (var-get lending-period)
)

(define-read-only (get-late-fee)
  (var-get late-fee)
)

(define-read-only (is-book-available (book-id uint))
  (match (map-get? books book-id)
    book-info (get available book-info)
    false
  )
)

(define-read-only (is-checkout-overdue (checkout-id uint))
  (match (map-get? checkouts checkout-id)
    checkout-info 
      (and 
        (not (get returned checkout-info))
        (> stacks-block-height (get due-block checkout-info))
      )
    false
  )
)

(define-read-only (get-checkout-status (checkout-id uint))
  (match (map-get? checkouts checkout-id)
    checkout-info 
      (if (get returned checkout-info)
        "returned"
        (if (> stacks-block-height (get due-block checkout-info))
          "overdue"
          "active"
        )
      )
    "not-found"
  )
)
