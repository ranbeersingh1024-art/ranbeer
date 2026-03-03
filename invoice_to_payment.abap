REPORT z_invoice_to_payment_demo.

"---------------------------------------------------------------
" Demo: Invoice to Payment flow for Accounts Payable in SAP
" 1) Post vendor invoice using BAPI_ACC_DOCUMENT_POST
" 2) Post outgoing payment using BAPI_ACC_DOCUMENT_POST
" Notes:
" - This is a template to adapt in your system.
" - Replace G/L accounts and document types as required.
" - Add clearing logic (F-44/BAPI for clearing) if needed.
"---------------------------------------------------------------

PARAMETERS: p_bukrs TYPE bukrs OBLIGATORY DEFAULT '1000',
            p_lifnr TYPE lifnr OBLIGATORY,
            p_waers TYPE waers OBLIGATORY DEFAULT 'USD',
            p_amt   TYPE wrbtr OBLIGATORY,
            p_tax   TYPE wrbtr DEFAULT '0',
            p_bldat TYPE bldat DEFAULT sy-datum,
            p_budat TYPE budat DEFAULT sy-datum,
            p_invgl TYPE hkont OBLIGATORY DEFAULT '400000', "Expense/Inventory G/L
            p_bankg TYPE hkont OBLIGATORY DEFAULT '110000'. "Bank G/L

DATA: gv_invoice_belnr TYPE belnr_d,
      gv_invoice_gjahr TYPE gjahr,
      gv_payment_belnr TYPE belnr_d,
      gv_payment_gjahr TYPE gjahr.

START-OF-SELECTION.
  PERFORM post_vendor_invoice.

  IF gv_invoice_belnr IS INITIAL.
    WRITE: / 'Invoice posting failed. Payment step skipped.'.
    RETURN.
  ENDIF.

  PERFORM post_outgoing_payment.

  IF gv_payment_belnr IS INITIAL.
    WRITE: / 'Payment posting failed.'.
  ELSE.
    WRITE: / 'Success - Invoice:', gv_invoice_belnr, gv_invoice_gjahr,
           / 'Success - Payment:', gv_payment_belnr, gv_payment_gjahr.
  ENDIF.

FORM post_vendor_invoice.
  DATA: ls_header   TYPE bapiache09,
        lt_gl       TYPE TABLE OF bapiacgl09,
        lt_ap       TYPE TABLE OF bapiacap09,
        lt_curr     TYPE TABLE OF bapiaccr09,
        lt_return   TYPE TABLE OF bapiret2,
        ls_gl       TYPE bapiacgl09,
        ls_ap       TYPE bapiacap09,
        ls_curr     TYPE bapiaccr09,
        lv_total    TYPE wrbtr.

  lv_total = p_amt + p_tax.

  ls_header-username   = sy-uname.
  ls_header-comp_code  = p_bukrs.
  ls_header-doc_type   = 'KR'.
  ls_header-doc_date   = p_bldat.
  ls_header-pstng_date = p_budat.
  ls_header-fisc_year  = sy-datum+0(4).
  ls_header-header_txt = |Vendor Invoice { p_lifnr }|.

  CLEAR ls_gl.
  ls_gl-itemno_acc = '0000000001'.
  ls_gl-gl_account = p_invgl.
  ls_gl-comp_code  = p_bukrs.
  ls_gl-item_text  = 'Invoice expense line'.
  APPEND ls_gl TO lt_gl.

  CLEAR ls_ap.
  ls_ap-itemno_acc = '0000000002'.
  ls_ap-vendor_no  = p_lifnr.
  ls_ap-comp_code  = p_bukrs.
  ls_ap-pmnttrms   = '0001'.
  ls_ap-item_text  = 'Vendor line'.
  APPEND ls_ap TO lt_ap.

  CLEAR ls_curr.
  ls_curr-itemno_acc = '0000000001'.
  ls_curr-currency   = p_waers.
  ls_curr-amt_doccur = lv_total.   "Debit expense
  APPEND ls_curr TO lt_curr.

  CLEAR ls_curr.
  ls_curr-itemno_acc = '0000000002'.
  ls_curr-currency   = p_waers.
  ls_curr-amt_doccur = - lv_total. "Credit vendor
  APPEND ls_curr TO lt_curr.

  CALL FUNCTION 'BAPI_ACC_DOCUMENT_POST'
    EXPORTING
      documentheader = ls_header
    IMPORTING
      obj_key        = DATA(lv_obj_key)
    TABLES
      accountgl      = lt_gl
      accountpayable = lt_ap
      currencyamount = lt_curr
      return         = lt_return.

  PERFORM log_bapi_return TABLES lt_return USING 'Invoice'.

  READ TABLE lt_return WITH KEY type = 'E' TRANSPORTING NO FIELDS.
  IF sy-subrc = 0.
    CALL FUNCTION 'BAPI_TRANSACTION_ROLLBACK'.
    CLEAR: gv_invoice_belnr, gv_invoice_gjahr.
    RETURN.
  ENDIF.

  CALL FUNCTION 'BAPI_TRANSACTION_COMMIT'
    EXPORTING
      wait = abap_true.

  gv_invoice_belnr = lv_obj_key+0(10).
  gv_invoice_gjahr = lv_obj_key+14(4).
ENDFORM.

FORM post_outgoing_payment.
  DATA: ls_header   TYPE bapiache09,
        lt_gl       TYPE TABLE OF bapiacgl09,
        lt_ap       TYPE TABLE OF bapiacap09,
        lt_curr     TYPE TABLE OF bapiaccr09,
        lt_return   TYPE TABLE OF bapiret2,
        ls_gl       TYPE bapiacgl09,
        ls_ap       TYPE bapiacap09,
        ls_curr     TYPE bapiaccr09,
        lv_total    TYPE wrbtr.

  lv_total = p_amt + p_tax.

  ls_header-username   = sy-uname.
  ls_header-comp_code  = p_bukrs.
  ls_header-doc_type   = 'KZ'.
  ls_header-doc_date   = sy-datum.
  ls_header-pstng_date = sy-datum.
  ls_header-fisc_year  = sy-datum+0(4).
  ls_header-header_txt = |Vendor Payment { p_lifnr }|.

  CLEAR ls_ap.
  ls_ap-itemno_acc = '0000000001'.
  ls_ap-vendor_no  = p_lifnr.
  ls_ap-comp_code  = p_bukrs.
  ls_ap-item_text  = 'Payment to vendor'.
  APPEND ls_ap TO lt_ap.

  CLEAR ls_gl.
  ls_gl-itemno_acc = '0000000002'.
  ls_gl-gl_account = p_bankg.
  ls_gl-comp_code  = p_bukrs.
  ls_gl-item_text  = 'Bank credit line'.
  APPEND ls_gl TO lt_gl.

  CLEAR ls_curr.
  ls_curr-itemno_acc = '0000000001'.
  ls_curr-currency   = p_waers.
  ls_curr-amt_doccur = lv_total.   "Debit vendor
  APPEND ls_curr TO lt_curr.

  CLEAR ls_curr.
  ls_curr-itemno_acc = '0000000002'.
  ls_curr-currency   = p_waers.
  ls_curr-amt_doccur = - lv_total. "Credit bank
  APPEND ls_curr TO lt_curr.

  CALL FUNCTION 'BAPI_ACC_DOCUMENT_POST'
    EXPORTING
      documentheader = ls_header
    IMPORTING
      obj_key        = DATA(lv_obj_key)
    TABLES
      accountgl      = lt_gl
      accountpayable = lt_ap
      currencyamount = lt_curr
      return         = lt_return.

  PERFORM log_bapi_return TABLES lt_return USING 'Payment'.

  READ TABLE lt_return WITH KEY type = 'E' TRANSPORTING NO FIELDS.
  IF sy-subrc = 0.
    CALL FUNCTION 'BAPI_TRANSACTION_ROLLBACK'.
    CLEAR: gv_payment_belnr, gv_payment_gjahr.
    RETURN.
  ENDIF.

  CALL FUNCTION 'BAPI_TRANSACTION_COMMIT'
    EXPORTING
      wait = abap_true.

  gv_payment_belnr = lv_obj_key+0(10).
  gv_payment_gjahr = lv_obj_key+14(4).
ENDFORM.

FORM log_bapi_return TABLES pt_return STRUCTURE bapiret2
                     USING  pv_step TYPE char20.
  LOOP AT pt_return ASSIGNING FIELD-SYMBOL(<ls_ret>).
    WRITE: / pv_step, <ls_ret>-type, <ls_ret>-id, <ls_ret>-number, <ls_ret>-message.
  ENDLOOP.
ENDFORM.
