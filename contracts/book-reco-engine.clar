(define-constant contract-owner tx-sender)
(define-constant err-not-auth (err u100))
(define-constant err-invalid-rating (err u102))

(define-constant max-recommendations u10)

(define-data-var allowed-caller (optional principal) none)

(define-map user-preferences principal
  { min-rating: uint, fav-genre: (string-ascii 32), fav-author: (string-ascii 32) })

(define-map user-borrowed { user: principal, book-id: uint } bool)

(define-map book-metadata uint 
  { genre: (string-ascii 32), author: (string-ascii 32), rating: uint })

(define-map user-stats principal
  { books-borrowed: uint, recommendations-shown: uint, recommendations-accepted: uint })

(define-map last-recommendations principal (list 10 uint))

(define-public (set-allowed-caller (caller principal))
  (begin 
    (asserts! (is-eq tx-sender contract-owner) err-not-auth)
    (var-set allowed-caller (some caller))
    (ok true)))

(define-public (set-preferences (min-rating uint) (genre (string-ascii 32)) (author (string-ascii 32)))
  (begin
    (asserts! (and (>= min-rating u0) (<= min-rating u100)) err-invalid-rating)
    (map-set user-preferences tx-sender 
      { min-rating: min-rating, fav-genre: genre, fav-author: author })
    (ok true)))

(define-public (record-borrow (user principal) (book-id uint) (genre (string-ascii 32)) (author (string-ascii 32)) (rating uint))
  (let ((is-authorized (or (is-eq tx-sender user) 
                          (match (var-get allowed-caller) c (is-eq tx-sender c) false))))
    (begin
      (asserts! is-authorized err-not-auth)
      (map-set user-borrowed { user: user, book-id: book-id } true)
      (map-set book-metadata book-id { genre: genre, author: author, rating: rating })
      (let ((current-stats (default-to { books-borrowed: u0, recommendations-shown: u0, recommendations-accepted: u0 }
                           (map-get? user-stats user))))
        (map-set user-stats user 
          (merge current-stats { books-borrowed: (+ (get books-borrowed current-stats) u1) })))
      (ok true))))

(define-public (generate-recommendations (book-ids (list 10 uint)))
  (let ((user-prefs (default-to { min-rating: u0, fav-genre: "", fav-author: "" } 
                     (map-get? user-preferences tx-sender))))
    (begin
      (map-set last-recommendations tx-sender book-ids)
      (let ((current-stats (default-to { books-borrowed: u0, recommendations-shown: u0, recommendations-accepted: u0 }
                           (map-get? user-stats tx-sender))))
        (map-set user-stats tx-sender 
          (merge current-stats { recommendations-shown: (+ (get recommendations-shown current-stats) (len book-ids)) })))
      (ok book-ids))))

(define-read-only (get-preferences (user principal))
  (default-to { min-rating: u0, fav-genre: "", fav-author: "" } 
              (map-get? user-preferences user)))

(define-read-only (get-last-recommendations (user principal))
  (default-to (list) (map-get? last-recommendations user)))

(define-read-only (get-book-metadata (book-id uint))
  (map-get? book-metadata book-id))

(define-read-only (get-user-stats (user principal))
  (default-to { books-borrowed: u0, recommendations-shown: u0, recommendations-accepted: u0 }
              (map-get? user-stats user)))

(define-read-only (has-borrowed (user principal) (book-id uint))
  (is-some (map-get? user-borrowed { user: user, book-id: book-id })))

(define-read-only (is-book-recommended (user principal) (book-id uint))
  (let ((last-recs (default-to (list) (map-get? last-recommendations user))))
    (is-some (index-of last-recs book-id))))

(define-read-only (calculate-recommendation-score (user principal) (book-id uint))
  (let ((user-prefs (get-preferences user))
        (book-meta (map-get? book-metadata book-id)))
    (match book-meta
      book-info
        (let ((rating-score (get rating book-info))
              (genre-bonus (if (is-eq (get fav-genre user-prefs) (get genre book-info)) u10 u0))
              (author-bonus (if (is-eq (get fav-author user-prefs) (get author book-info)) u15 u0)))
          (+ rating-score genre-bonus author-bonus))
      u0)))
