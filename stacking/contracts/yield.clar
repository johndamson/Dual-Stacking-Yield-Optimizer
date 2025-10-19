;; Dual Stacking Yield Optimizer - Robust Smart Contract
;; Enables dual-token staking with optimized yield distribution

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-UNAUTHORIZED (err u401))
(define-constant ERR-INVALID-AMOUNT (err u400))
(define-constant ERR-INSUFFICIENT-BALANCE (err u402))
(define-constant ERR-POOL-INACTIVE (err u403))
(define-constant ERR-ZERO-SUPPLY (err u404))

;; Data Variables
(define-data-var pool-a-active bool true)
(define-data-var pool-b-active bool true)
(define-data-var total-staked-a uint u0)
(define-data-var total-staked-b uint u0)
(define-data-var reward-rate-a uint u100)
(define-data-var reward-rate-b uint u100)
(define-data-var last-reward-block uint block-height)
(define-data-var fee-percentage uint u2)

;; Maps for user data
(define-map user-stake-a principal uint)
(define-map user-stake-b principal uint)
(define-map user-rewards-a principal uint)
(define-map user-rewards-b principal uint)
(define-map user-last-claim principal uint)

;; Stake in Pool A
(define-public (stake-pool-a (amount uint))
  (begin
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (asserts! (var-get pool-a-active) ERR-POOL-INACTIVE)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (let ((current-stake (default-to u0 (map-get? user-stake-a tx-sender))))
      (map-set user-stake-a tx-sender (+ current-stake amount))
      (var-set total-staked-a (+ (var-get total-staked-a) amount))
      (ok amount))))

;; Stake in Pool B
(define-public (stake-pool-b (amount uint))
  (begin
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (asserts! (var-get pool-b-active) ERR-POOL-INACTIVE)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (let ((current-stake (default-to u0 (map-get? user-stake-b tx-sender))))
      (map-set user-stake-b tx-sender (+ current-stake amount))
      (var-set total-staked-b (+ (var-get total-staked-b) amount))
      (ok amount))))

;; Calculate rewards for Pool A
(define-private (calculate-rewards-a (user principal) (blocks uint))
  (let ((stake (default-to u0 (map-get? user-stake-a user)))
        (rate (var-get reward-rate-a)))
    (/ (* stake rate blocks) u10000)))

;; Calculate rewards for Pool B
(define-private (calculate-rewards-b (user principal) (blocks uint))
  (let ((stake (default-to u0 (map-get? user-stake-b user)))
        (rate (var-get reward-rate-b)))
    (/ (* stake rate blocks) u10000)))

;; Claim rewards from Pool A
(define-public (claim-rewards-a)
  (let ((user tx-sender)
        (blocks (- block-height (default-to block-height (map-get? user-last-claim user))))
        (pending-reward (calculate-rewards-a user blocks))
        (fee (/ (* pending-reward (var-get fee-percentage)) u100)))
    (begin
      (asserts! (> pending-reward u0) ERR-INVALID-AMOUNT)
      (let ((net-reward (- pending-reward fee)))
        (try! (stx-transfer? net-reward (as-contract tx-sender) user))
        (map-set user-rewards-a user (+ (default-to u0 (map-get? user-rewards-a user)) net-reward))
        (map-set user-last-claim user block-height)
        (ok net-reward)))))

;; Claim rewards from Pool B
(define-public (claim-rewards-b)
  (let ((user tx-sender)
        (blocks (- block-height (default-to block-height (map-get? user-last-claim user))))
        (pending-reward (calculate-rewards-b user blocks))
        (fee (/ (* pending-reward (var-get fee-percentage)) u100)))
    (begin
      (asserts! (> pending-reward u0) ERR-INVALID-AMOUNT)
      (let ((net-reward (- pending-reward fee)))
        (try! (stx-transfer? net-reward (as-contract tx-sender) user))
        (map-set user-rewards-b user (+ (default-to u0 (map-get? user-rewards-b user)) net-reward))
        (map-set user-last-claim user block-height)
        (ok net-reward)))))

;; Unstake from Pool A
(define-public (unstake-pool-a (amount uint))
  (let ((user tx-sender)
        (current-stake (default-to u0 (map-get? user-stake-a user))))
    (begin
      (asserts! (> amount u0) ERR-INVALID-AMOUNT)
      (asserts! (>= current-stake amount) ERR-INSUFFICIENT-BALANCE)
      (try! (stx-transfer? amount (as-contract tx-sender) user))
      (map-set user-stake-a user (- current-stake amount))
      (var-set total-staked-a (- (var-get total-staked-a) amount))
      (ok amount))))

;; Unstake from Pool B
(define-public (unstake-pool-b (amount uint))
  (let ((user tx-sender)
        (current-stake (default-to u0 (map-get? user-stake-b user))))
    (begin
      (asserts! (> amount u0) ERR-INVALID-AMOUNT)
      (asserts! (>= current-stake amount) ERR-INSUFFICIENT-BALANCE)
      (try! (stx-transfer? amount (as-contract tx-sender) user))
      (map-set user-stake-b user (- current-stake amount))
      (var-set total-staked-b (- (var-get total-staked-b) amount))
      (ok amount))))

;; Get user stake in Pool A
(define-read-only (get-stake-a (user principal))
  (default-to u0 (map-get? user-stake-a user)))

;; Get user stake in Pool B
(define-read-only (get-stake-b (user principal))
  (default-to u0 (map-get? user-stake-b user)))

;; Get total rewards claimed from Pool A
(define-read-only (get-total-rewards-a (user principal))
  (default-to u0 (map-get? user-rewards-a user)))

;; Get total rewards claimed from Pool B
(define-read-only (get-total-rewards-b (user principal))
  (default-to u0 (map-get? user-rewards-b user)))

;; Get pool statistics
(define-read-only (get-pool-stats)
  (ok {
    total-staked-a: (var-get total-staked-a),
    total-staked-b: (var-get total-staked-b),
    reward-rate-a: (var-get reward-rate-a),
    reward-rate-b: (var-get reward-rate-b),
    pool-a-active: (var-get pool-a-active),
    pool-b-active: (var-get pool-b-active)
  }))

;; Admin: Update reward rate for Pool A
(define-public (update-reward-rate-a (new-rate uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (asserts! (<= new-rate u10000) ERR-INVALID-AMOUNT)
    (var-set reward-rate-a new-rate)
    (ok new-rate)))

;; Admin: Update reward rate for Pool B
(define-public (update-reward-rate-b (new-rate uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (asserts! (<= new-rate u10000) ERR-INVALID-AMOUNT)
    (var-set reward-rate-b new-rate)
    (ok new-rate)))

;; Admin: Toggle pool status
(define-public (toggle-pool-a)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (var-set pool-a-active (not (var-get pool-a-active)))
    (ok (var-get pool-a-active))))

;; Admin: Toggle pool status
(define-public (toggle-pool-b)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (var-set pool-b-active (not (var-get pool-b-active)))
    (ok (var-get pool-b-active))))

;; Admin: Update fee percentage
(define-public (update-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (asserts! (<= new-fee u100) ERR-INVALID-AMOUNT)
    (var-set fee-percentage new-fee)
    (ok new-fee)))
