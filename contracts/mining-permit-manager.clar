;; Mining Permit Manager
;; Comprehensive smart contract for processing mining permits, monitoring environmental compliance,
;; tracking reclamation bonds, scheduling inspections, and ensuring regulatory adherence

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-status (err u103))
(define-constant err-insufficient-bond (err u104))
(define-constant err-permit-expired (err u105))
(define-constant err-already-exists (err u106))

;; Data Variables
(define-data-var permit-id-nonce uint u0)
(define-data-var inspection-id-nonce uint u0)
(define-data-var report-id-nonce uint u0)

;; Permit status codes
(define-constant status-pending u1)
(define-constant status-approved u2)
(define-constant status-active u3)
(define-constant status-suspended u4)
(define-constant status-revoked u5)
(define-constant status-expired u6)

;; Data Maps

;; Mining operators registry
(define-map operators
    { operator-id: principal }
    {
        company-name: (string-ascii 100),
        registration-number: (string-ascii 50),
        is-authorized: bool,
        active-permits: uint,
        violations: uint
    }
)

;; Mining permits
(define-map permits
    { permit-id: uint }
    {
        operator: principal,
        permit-type: (string-ascii 50),
        location: (string-ascii 150),
        resource-type: (string-ascii 50),
        status: uint,
        issue-date: uint,
        expiry-date: uint,
        area-hectares: uint,
        required-bond: uint,
        bond-deposited: uint
    }
)

;; Environmental monitoring reports
(define-map environmental-reports
    { report-id: uint }
    {
        permit-id: uint,
        operator: principal,
        report-date: uint,
        air-quality-index: uint,
        water-quality-index: uint,
        soil-contamination-level: uint,
        wildlife-impact-score: uint,
        compliance-status: bool,
        inspector: principal
    }
)

;; Reclamation bonds
(define-map reclamation-bonds
    { permit-id: uint }
    {
        total-amount: uint,
        deposited-amount: uint,
        released-amount: uint,
        deposit-date: uint,
        is-fully-deposited: bool,
        reclamation-progress: uint,
        release-authorized: bool
    }
)

;; Safety inspections
(define-map inspections
    { inspection-id: uint }
    {
        permit-id: uint,
        inspector: principal,
        inspection-date: uint,
        inspection-type: (string-ascii 50),
        findings: (string-ascii 300),
        violations-found: uint,
        passed: bool,
        follow-up-required: bool,
        next-inspection: (optional uint)
    }
)

;; Inspector registry
(define-map inspectors
    { inspector-id: principal }
    {
        name: (string-ascii 100),
        certification: (string-ascii 50),
        specialization: (string-ascii 100),
        is-authorized: bool
    }
)

;; Violations tracking
(define-map violations
    { permit-id: uint, violation-number: uint }
    {
        violation-date: uint,
        violation-type: (string-ascii 100),
        severity: uint,
        fine-amount: uint,
        corrective-action: (string-ascii 300),
        resolved: bool,
        resolution-date: (optional uint)
    }
)

;; Violation counter per permit
(define-map permit-violation-count
    { permit-id: uint }
    { count: uint }
)

;; Read-only functions

(define-read-only (get-operator (operator principal))
    (map-get? operators { operator-id: operator })
)

(define-read-only (get-permit (id uint))
    (map-get? permits { permit-id: id })
)

(define-read-only (get-environmental-report (id uint))
    (map-get? environmental-reports { report-id: id })
)

(define-read-only (get-reclamation-bond (permit-id uint))
    (map-get? reclamation-bonds { permit-id: permit-id })
)

(define-read-only (get-inspection (id uint))
    (map-get? inspections { inspection-id: id })
)

(define-read-only (get-inspector (inspector principal))
    (map-get? inspectors { inspector-id: inspector })
)

(define-read-only (get-violation (permit-id uint) (violation-num uint))
    (map-get? violations { permit-id: permit-id, violation-number: violation-num })
)

(define-read-only (is-operator-authorized (operator principal))
    (match (get-operator operator)
        operator-data (get is-authorized operator-data)
        false
    )
)

(define-read-only (is-inspector-authorized (inspector principal))
    (match (get-inspector inspector)
        inspector-data (get is-authorized inspector-data)
        false
    )
)

;; Public functions

;; Register mining operator
(define-public (register-operator
    (operator principal)
    (company (string-ascii 100))
    (registration (string-ascii 50)))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (ok (map-set operators
            { operator-id: operator }
            {
                company-name: company,
                registration-number: registration,
                is-authorized: true,
                active-permits: u0,
                violations: u0
            }
        ))
    )
)

;; Register inspector
(define-public (register-inspector
    (inspector principal)
    (name (string-ascii 100))
    (cert (string-ascii 50))
    (spec (string-ascii 100)))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (ok (map-set inspectors
            { inspector-id: inspector }
            {
                name: name,
                certification: cert,
                specialization: spec,
                is-authorized: true
            }
        ))
    )
)

;; Apply for mining permit
(define-public (apply-for-permit
    (permit-type (string-ascii 50))
    (location (string-ascii 150))
    (resource (string-ascii 50))
    (area uint)
    (expiry-blocks uint))
    (let
        (
            (permit-id (+ (var-get permit-id-nonce) u1))
            (current-block stacks-block-height)
            (required-bond (* area u1000))
        )
        (asserts! (is-operator-authorized tx-sender) err-unauthorized)
        
        (map-set permits
            { permit-id: permit-id }
            {
                operator: tx-sender,
                permit-type: permit-type,
                location: location,
                resource-type: resource,
                status: status-pending,
                issue-date: current-block,
                expiry-date: (+ current-block expiry-blocks),
                area-hectares: area,
                required-bond: required-bond,
                bond-deposited: u0
            }
        )
        
        (var-set permit-id-nonce permit-id)
        (ok permit-id)
    )
)

;; Approve permit
(define-public (approve-permit (permit-id uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (match (get-permit permit-id)
            permit-data
            (begin
                (map-set permits
                    { permit-id: permit-id }
                    (merge permit-data { status: status-approved })
                )
                (match (get-operator (get operator permit-data))
                    operator-data
                    (map-set operators
                        { operator-id: (get operator permit-data) }
                        (merge operator-data {
                            active-permits: (+ (get active-permits operator-data) u1)
                        })
                    )
                    false
                )
                (ok true)
            )
            err-not-found
        )
    )
)

;; Deposit reclamation bond
(define-public (deposit-bond (permit-id uint) (amount uint))
    (begin
        (asserts! (is-operator-authorized tx-sender) err-unauthorized)
        (match (get-permit permit-id)
            permit-data
            (begin
                (asserts! (is-eq (get operator permit-data) tx-sender) err-unauthorized)
                (let
                    (
                        (new-deposited (+ (get bond-deposited permit-data) amount))
                        (required (get required-bond permit-data))
                    )
                    (map-set permits
                        { permit-id: permit-id }
                        (merge permit-data { bond-deposited: new-deposited })
                    )
                    (map-set reclamation-bonds
                        { permit-id: permit-id }
                        {
                            total-amount: required,
                            deposited-amount: new-deposited,
                            released-amount: u0,
                            deposit-date: stacks-block-height,
                            is-fully-deposited: (>= new-deposited required),
                            reclamation-progress: u0,
                            release-authorized: false
                        }
                    )
                    (ok true)
                )
            )
            err-not-found
        )
    )
)

;; Submit environmental report
(define-public (submit-environmental-report
    (permit-id uint)
    (air-quality uint)
    (water-quality uint)
    (soil-contamination uint)
    (wildlife-impact uint))
    (let
        (
            (report-id (+ (var-get report-id-nonce) u1))
            (compliance (and (and (<= air-quality u50) (<= water-quality u50))
                            (and (<= soil-contamination u50) (<= wildlife-impact u50))))
        )
        (asserts! (is-inspector-authorized tx-sender) err-unauthorized)
        
        (map-set environmental-reports
            { report-id: report-id }
            {
                permit-id: permit-id,
                operator: tx-sender,
                report-date: stacks-block-height,
                air-quality-index: air-quality,
                water-quality-index: water-quality,
                soil-contamination-level: soil-contamination,
                wildlife-impact-score: wildlife-impact,
                compliance-status: compliance,
                inspector: tx-sender
            }
        )
        
        (var-set report-id-nonce report-id)
        (ok report-id)
    )
)

;; Schedule inspection
(define-public (schedule-inspection
    (permit-id uint)
    (inspection-type (string-ascii 50))
    (findings (string-ascii 300))
    (violations-count uint)
    (passed bool))
    (let
        (
            (inspection-id (+ (var-get inspection-id-nonce) u1))
        )
        (asserts! (is-inspector-authorized tx-sender) err-unauthorized)
        
        (map-set inspections
            { inspection-id: inspection-id }
            {
                permit-id: permit-id,
                inspector: tx-sender,
                inspection-date: stacks-block-height,
                inspection-type: inspection-type,
                findings: findings,
                violations-found: violations-count,
                passed: passed,
                follow-up-required: (not passed),
                next-inspection: none
            }
        )
        
        (var-set inspection-id-nonce inspection-id)
        (ok inspection-id)
    )
)

;; Record violation
(define-public (record-violation
    (permit-id uint)
    (violation-type (string-ascii 100))
    (severity uint)
    (fine uint)
    (corrective-action (string-ascii 300)))
    (let
        (
            (current-count (default-to u0 
                (get count (map-get? permit-violation-count { permit-id: permit-id }))))
            (new-count (+ current-count u1))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        
        (map-set violations
            { permit-id: permit-id, violation-number: new-count }
            {
                violation-date: stacks-block-height,
                violation-type: violation-type,
                severity: severity,
                fine-amount: fine,
                corrective-action: corrective-action,
                resolved: false,
                resolution-date: none
            }
        )
        
        (map-set permit-violation-count
            { permit-id: permit-id }
            { count: new-count }
        )
        
        (ok new-count)
    )
)

;; Suspend permit
(define-public (suspend-permit (permit-id uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (match (get-permit permit-id)
            permit-data
            (ok (map-set permits
                { permit-id: permit-id }
                (merge permit-data { status: status-suspended })
            ))
            err-not-found
        )
    )
)

