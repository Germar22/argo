/*
  ActiveOne SOA - Current Balance per Customer
  Pipeline name: statement

  Output grain:
    - One row per invoice
    - One row per payment_invoices allocation

  CURRENT_BALANCE is the net customer balance repeated on each row for that
  customer. In the RTM, the customer footer should show one balance per customer.
  The RTM's CustomerTotalBalance and TotalBalance variables sum AMOUNT, so they
  calculate the customer and grand totals from the same transaction rows.

  Scope limitation:
    This query includes invoice amounts and payment_invoices.AMOUNT_APPLIED only.
    It does not yet include discounts, tax credits/withholding, credit memos,
    unapplied credits, or other adjustments. Reconcile these before production use.
*/
WITH transaction_rows AS (
    /* One debit row per invoice */
    SELECT
        i.CUSTOMER_ID AS CUSTOMER_ID,
        c.NAME AS CUSTOMER_NAME,
        i.ID AS DOCUMENT_ID,
        i.CODE AS DOCUMENT_CODE,
        i.DATE AS DOCUMENT_DATE,
        i.DUE_DATE AS DUE_DATE,
        'Invoice' AS DOCUMENT_TYPE_DESC,
        10 AS SORT_ORDER,
        CONCAT('Invoice #', i.CODE) AS LINE_INFO,
        CAST(COALESCE(i.AMOUNT, 0) AS DECIMAL(18,4)) AS AMOUNT
    FROM invoice i
    INNER JOIN contact c
        ON c.ID = i.CUSTOMER_ID

    UNION ALL

    /* One credit row per invoice allocation on a payment */
    SELECT
        p.CUSTOMER_ID AS CUSTOMER_ID,
        c.NAME AS CUSTOMER_NAME,
        p.ID AS DOCUMENT_ID,
        p.CODE AS DOCUMENT_CODE,
        p.DATE AS DOCUMENT_DATE,
        p.DATE AS DUE_DATE,
        'Payment' AS DOCUMENT_TYPE_DESC,
        20 AS SORT_ORDER,
        CONCAT(
            'Applied to Invoice #', i.CODE,
            ' / Applied: ', FORMAT(pi.AMOUNT_APPLIED, 2)
        ) AS LINE_INFO,
        CAST(-COALESCE(pi.AMOUNT_APPLIED, 0) AS DECIMAL(18,4)) AS AMOUNT
    FROM payment p
    INNER JOIN payment_invoices pi
        ON pi.PAYMENT_ID = p.ID
    INNER JOIN invoice i
        ON i.ID = pi.INVOICE_ID
    INNER JOIN contact c
        ON c.ID = p.CUSTOMER_ID
    WHERE COALESCE(pi.AMOUNT_APPLIED, 0) <> 0
),
customer_balances AS (
    SELECT
        tr.CUSTOMER_ID,
        CAST(SUM(tr.AMOUNT) AS DECIMAL(18,4)) AS CURRENT_BALANCE
    FROM transaction_rows tr
    GROUP BY tr.CUSTOMER_ID
)
SELECT
    tr.CUSTOMER_ID,
    tr.CUSTOMER_NAME,
    tr.DOCUMENT_ID,
    tr.DOCUMENT_CODE,
    tr.DOCUMENT_DATE,
    tr.DUE_DATE,
    tr.DOCUMENT_TYPE_DESC,
    tr.LINE_INFO,
    tr.AMOUNT,
    cb.CURRENT_BALANCE
FROM transaction_rows tr
INNER JOIN customer_balances cb
    ON cb.CUSTOMER_ID = tr.CUSTOMER_ID
ORDER BY
    tr.CUSTOMER_NAME,
    tr.CUSTOMER_ID,
    tr.DOCUMENT_DATE,
    tr.SORT_ORDER,
    tr.DOCUMENT_ID,
    tr.DOCUMENT_CODE,
    tr.LINE_INFO;
