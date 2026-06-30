CLASS lsc_zi_t071_pohdr DEFINITION INHERITING FROM cl_abap_behavior_saver.
  PROTECTED SECTION.
    METHODS save_modified     REDEFINITION.
ENDCLASS.


CLASS lhc_zi_t071_pohdr DEFINITION INHERITING FROM cl_abap_behavior_handler.
  PRIVATE SECTION.

    METHODS get_instance_authorizations FOR INSTANCE AUTHORIZATION
      IMPORTING keys REQUEST requested_authorizations FOR Head RESULT result.

    METHODS get_instance_features FOR INSTANCE FEATURES
      IMPORTING keys REQUEST requested_features FOR Head RESULT result.

    METHODS earlynumbering_create FOR NUMBERING
      IMPORTING entities FOR CREATE Head.

    METHODS uploadexcel FOR MODIFY
      IMPORTING keys FOR ACTION Head~uploadexcel RESULT result.

    METHODS downloadTemplate FOR MODIFY
      IMPORTING keys FOR ACTION Head~downloadTemplate RESULT result.

*    METHODS refreshData FOR MODIFY              " <-- add this
*      IMPORTING keys FOR ACTION Head~refreshData RESULT result.

ENDCLASS.



CLASS lhc_zi_t071_pohdr IMPLEMENTATION.
  METHOD get_instance_authorizations.
  ENDMETHOD.

  METHOD get_instance_features.

    READ ENTITIES OF zi_t071_pohdr IN LOCAL MODE
      ENTITY Head
        FIELDS ( UploadId )
        WITH CORRESPONDING #( keys )
      RESULT DATA(lt_head).

    result = VALUE #(
      FOR ls_head IN lt_head (
        %tky = ls_head-%tky
        %action-uploadexcel = COND #(
          WHEN ls_head-%is_draft = '01'
          THEN if_abap_behv=>fc-o-enabled
          ELSE if_abap_behv=>fc-o-disabled
        )
      )
    ).

  ENDMETHOD.

  METHOD earlynumbering_create.

    LOOP AT entities ASSIGNING FIELD-SYMBOL(<ls_entity>).

      DATA(lv_uuid) = COND sysuuid_x16(
        WHEN <ls_entity>-UploadId IS NOT INITIAL
        THEN <ls_entity>-UploadId
        ELSE cl_system_uuid=>create_uuid_x16_static( ) ).

      APPEND VALUE #(
        %cid     = <ls_entity>-%cid
         %is_draft = <ls_entity>-%is_draft
        %key     = <ls_entity>-%key
        UploadId = lv_uuid
      ) TO mapped-head.

    ENDLOOP.

  ENDMETHOD.

  METHOD uploadexcel.

    " Step 1: Read the uploaded attachment from the header entity
    READ ENTITIES OF zi_t071_pohdr IN LOCAL MODE
      ENTITY Head
        ALL FIELDS
        WITH CORRESPONDING #( keys )
      RESULT DATA(lt_hdr).

    READ TABLE lt_hdr INTO DATA(ls_hdr) INDEX 1.
    IF sy-subrc <> 0 OR ls_hdr-Attachment IS INITIAL.
      APPEND VALUE #( %tky = keys[ 1 ]-%tky ) TO failed-head.
      APPEND VALUE #(
        %tky = keys[ 1 ]-%tky
        %msg = new_message_with_text(
                 severity = if_abap_behv_message=>severity-error
                 text     = 'No file attached to upload' )
      ) TO reported-head.
      RETURN.
    ENDIF.

    DATA(lv_attachment) = ls_hdr-Attachment.

    " Step 2: Parse Excel using XCO API
    TYPES: BEGIN OF ty_excel_row,
             po_id        TYPE int3,
             l_type       TYPE c LENGTH 1,
             company_code TYPE bukrs,
             doc_type     TYPE bsart,
             vendor       TYPE lifnr,
             purch_org    TYPE ekorg,
             pur_group    TYPE ekgrp,
             doc_date     TYPE string,
             item         TYPE string,
             material     TYPE string,
             plant        TYPE werks_d,
             quantity     TYPE string,
             price        TYPE string,
*             currency     TYPE string,
           END OF ty_excel_row.

    DATA lt_excel TYPE STANDARD TABLE OF ty_excel_row WITH DEFAULT KEY.

    TRY.
        DATA(lo_xlsx) = xco_cp_xlsx=>document->for_file_content(
          iv_file_content = lv_attachment )->read_access( ).
        DATA(lo_worksheet) = lo_xlsx->get_workbook( )->worksheet->at_position( 1 ).
        DATA(lo_selection_pattern) =
          xco_cp_xlsx_selection=>pattern_builder->simple_from_to( )->get_pattern( ).
        lo_worksheet->select( lo_selection_pattern )->row_stream( )->operation->write_to(
            REF #( lt_excel )
          )->set_value_transformation(
            xco_cp_xlsx_read_access=>value_transformation->string_value
          )->if_xco_xlsx_ra_operation~execute( ).
      CATCH cx_root INTO DATA(lx_error).
        APPEND VALUE #( %tky = keys[ 1 ]-%tky ) TO failed-head.
        APPEND VALUE #(
          %tky = keys[ 1 ]-%tky
          %msg = new_message_with_text(
                   severity = if_abap_behv_message=>severity-error
                   text     = lx_error->get_text( ) )
        ) TO reported-head.
        RETURN.
    ENDTRY.

    IF lt_excel IS NOT INITIAL.
      DELETE lt_excel INDEX 1.
    ENDIF.

    " Step 3: Forward-fill header columns into blank rows
    DATA ls_last_header LIKE LINE OF lt_excel.
    CLEAR ls_last_header.

    LOOP AT lt_excel ASSIGNING FIELD-SYMBOL(<ls_row>).
      IF <ls_row>-company_code IS NOT INITIAL.
        ls_last_header = <ls_row>.
      ELSE.
        <ls_row>-po_id        = ls_last_header-po_id.
        <ls_row>-company_code = ls_last_header-company_code.
        <ls_row>-l_type       = ls_last_header-l_type.
        <ls_row>-doc_type      = ls_last_header-doc_type.
        <ls_row>-vendor        = ls_last_header-vendor.
        <ls_row>-purch_org     = ls_last_header-purch_org.
        <ls_row>-pur_group     = ls_last_header-pur_group.
        <ls_row>-doc_date      = ls_last_header-doc_date.
      ENDIF.
    ENDLOOP.

    DELETE lt_excel WHERE material IS INITIAL.

    " Add Step 3.5: Validate Excel data

*    DATA lt_messages TYPE TABLE OF string.
*    DATA lv_has_error TYPE abap_bool VALUE abap_false.
*
*    LOOP AT lt_excel ASSIGNING FIELD-SYMBOL(<ls_val>).
*
*      DATA(lv_row) = sy-tabix + 1.  " +1 because header row was deleted
*
*      " --- Required fields ---
*      IF <ls_val>-company_code IS INITIAL.
*        APPEND |Row { lv_row }: Company Code is required| TO lt_messages.
*        lv_has_error = abap_true.
*      ENDIF.
*
*      IF <ls_val>-vendor IS INITIAL.
*        APPEND |Row { lv_row }: Vendor is required| TO lt_messages.
*        lv_has_error = abap_true.
*      ENDIF.
*
*      IF <ls_val>-purch_org IS INITIAL.
*        APPEND |Row { lv_row }: Purchasing Org is required| TO lt_messages.
*        lv_has_error = abap_true.
*      ENDIF.
*
*      IF <ls_val>-material IS INITIAL.
*        APPEND |Row { lv_row }: Material is required| TO lt_messages.
*        lv_has_error = abap_true.
*      ENDIF.
*
*      IF <ls_val>-plant IS INITIAL.
*        APPEND |Row { lv_row }: Plant is required| TO lt_messages.
*        lv_has_error = abap_true.
*      ENDIF.
*
*      IF <ls_val>-quantity IS INITIAL.
*        APPEND |Row { lv_row }: Quantity is required| TO lt_messages.
*        lv_has_error = abap_true.
*      ENDIF.
*
*      IF <ls_val>-price IS INITIAL.
*        APPEND |Row { lv_row }: Price is required| TO lt_messages.
*        lv_has_error = abap_true.
*      ENDIF.
*
*      IF <ls_val>-item IS INITIAL.
*        APPEND |Row { lv_row }: Item number is required| TO lt_messages.
*        lv_has_error = abap_true.
*      ENDIF.
*
*      " --- Value existence checks ---
*      IF <ls_val>-company_code IS NOT INITIAL.
*        SELECT SINGLE bukrs FROM t001
*          WHERE bukrs = @<ls_val>-company_code
*          INTO @DATA(lv_bukrs).
*        IF sy-subrc <> 0.
*          APPEND |Row { lv_row }: Company Code { <ls_val>-company_code } does not exist| TO lt_messages.
*          lv_has_error = abap_true.
*        ENDIF.
*        CLEAR lv_bukrs.
*      ENDIF.
*
*      IF <ls_val>-vendor IS NOT INITIAL.
*        DATA(lv_vendor_padded) = |{ CONV lifnr( <ls_val>-vendor ) ALPHA = IN }|.
*        SELECT SINGLE lifnr FROM lfa1
*          WHERE lifnr = @lv_vendor_padded
*          INTO @DATA(lv_lifnr).
*        IF sy-subrc <> 0.
*          APPEND |Row { lv_row }: Vendor { <ls_val>-vendor } does not exist| TO lt_messages.
*          lv_has_error = abap_true.
*        ENDIF.
*        CLEAR: lv_lifnr, lv_vendor_padded.
*      ENDIF.
*
*      IF <ls_val>-material IS NOT INITIAL.
*        DATA(lv_matnr_check) = |{ CONV matnr( <ls_val>-material ) ALPHA = IN }|.
*        SELECT SINGLE matnr FROM mara
*          WHERE matnr = @lv_matnr_check
*          INTO @DATA(lv_matnr).
*        IF sy-subrc <> 0.
*          APPEND |Row { lv_row }: Material { <ls_val>-material } does not exist| TO lt_messages.
*          lv_has_error = abap_true.
*        ENDIF.
*        CLEAR: lv_matnr, lv_matnr_check.
*      ENDIF.
*
*      IF <ls_val>-plant IS NOT INITIAL.
*        SELECT SINGLE werks FROM t001w
*          WHERE werks = @<ls_val>-plant
*          INTO @DATA(lv_werks).
*        IF sy-subrc <> 0.
*          APPEND |Row { lv_row }: Plant { <ls_val>-plant } does not exist| TO lt_messages.
*          lv_has_error = abap_true.
*        ENDIF.
*        CLEAR lv_werks.
*      ENDIF.
*
*    ENDLOOP.
*
*    " --- If errors found, stop and report all messages ---
*    IF lv_has_error = abap_true.
*      APPEND VALUE #( %tky = keys[ 1 ]-%tky ) TO failed-head.
*
*      LOOP AT lt_messages INTO DATA(lv_msg).
*        APPEND VALUE #(
*          %tky = keys[ 1 ]-%tky
*          %msg = new_message_with_text(
*            severity = if_abap_behv_message=>severity-error
*            text     = lv_msg )
*        ) TO reported-head.
*      ENDLOOP.
*
*      RETURN.   " Stop here — don't create any items
*    ENDIF.

    " Step 4: Build child Items rows — PoNumber left blank, filled later in save()
    DATA lt_items  TYPE TABLE FOR CREATE zi_t071_pohdr\_items.
    DATA ls_item   LIKE LINE OF lt_items.
    DATA lt_target LIKE ls_item-%target.
    DATA ls_target LIKE LINE OF lt_target.
    CLEAR: lt_items, lt_target.

    LOOP AT lt_excel ASSIGNING FIELD-SYMBOL(<ls_row2>).

      DATA(lv_matnr_long2) = |{ CONV matnr( <ls_row2>-material ) ALPHA = IN }|.

      CLEAR ls_target.
      ls_target-%is_draft   = keys[ 1 ]-%is_draft.
      ls_target-PoId        = <ls_row2>-po_id.
      ls_target-LType       = <ls_row2>-l_type.
      ls_target-CompanyCode = <ls_row2>-company_code.
      ls_target-DocType     = <ls_row2>-doc_type.
      ls_target-Vendor      = |{ CONV lifnr( <ls_row2>-vendor ) ALPHA = IN }|.
      ls_target-PurchOrg    = <ls_row2>-purch_org.
      ls_target-PurGroup    = <ls_row2>-pur_group.
      ls_target-Material    = lv_matnr_long2+22(18).
      ls_target-Plant       = <ls_row2>-plant.
      ls_target-Item        = CONV ebelp( <ls_row2>-item ).
      ls_target-Quantity    = CONV menge_d( <ls_row2>-quantity ).
      ls_target-Unit        = 'EA'.
      ls_target-Price    = CONV netpr( <ls_row2>-price ).
      ls_target-Currency = 'INR'.

      IF <ls_row2>-doc_date IS NOT INITIAL AND strlen( <ls_row2>-doc_date ) = 10.
        ls_target-DocDate =
          |{ <ls_row2>-doc_date+6(4) }{ <ls_row2>-doc_date+3(2) }{ <ls_row2>-doc_date(2) }|.
      ENDIF.

      ls_target-%control-PoId        = if_abap_behv=>mk-on.
      ls_target-%control-LType       = if_abap_behv=>mk-on.
      ls_target-%control-CompanyCode = if_abap_behv=>mk-on.
      ls_target-%control-DocType     = if_abap_behv=>mk-on.
      ls_target-%control-Vendor      = if_abap_behv=>mk-on.
      ls_target-%control-PurchOrg    = if_abap_behv=>mk-on.
      ls_target-%control-PurGroup    = if_abap_behv=>mk-on.
      ls_target-%control-DocDate     = if_abap_behv=>mk-on.
      ls_target-%control-Item        = if_abap_behv=>mk-on.
      ls_target-%control-Material    = if_abap_behv=>mk-on.
      ls_target-%control-Plant       = if_abap_behv=>mk-on.
      ls_target-%control-Quantity    = if_abap_behv=>mk-on.
      ls_target-%control-Unit        = if_abap_behv=>mk-on.
      ls_target-%control-Price       = if_abap_behv=>mk-on.
      ls_target-%control-Currency    = if_abap_behv=>mk-on.

      APPEND ls_target TO lt_target.

    ENDLOOP.

    CLEAR ls_item.
    ls_item-%is_draft     = keys[ 1 ]-%is_draft.
    ls_item-%key-UploadId = ls_hdr-UploadId.
    ls_item-%target       = lt_target.
    APPEND ls_item TO lt_items.

    " Step 5: Delete any previously parsed items (re-upload case)
    READ ENTITIES OF zi_t071_pohdr IN LOCAL MODE
      ENTITY Head BY \_items
      ALL FIELDS WITH CORRESPONDING #( keys )
      RESULT DATA(lt_existing_items).

    IF lt_existing_items IS NOT INITIAL.
      MODIFY ENTITIES OF zi_t071_pohdr IN LOCAL MODE
        ENTITY Items DELETE FROM VALUE #(
          FOR ls_existing IN lt_existing_items (
            %key      = ls_existing-%key
            %is_draft = ls_existing-%is_draft
          )
        ).
    ENDIF.

    " Step 6: Create new items via composition
    IF lt_items IS NOT INITIAL.
      MODIFY ENTITIES OF zi_t071_pohdr IN LOCAL MODE
        ENTITY Head CREATE BY \_items
        AUTO FILL CID
        WITH lt_items
        FAILED DATA(lt_create_failed)
        REPORTED DATA(lt_create_reported).
    ENDIF.

    " Step 7 Return updated header record as action result
    result = VALUE #( FOR ls IN lt_hdr
                      ( %tky   = ls-%tky
                        %param = ls ) ).

  ENDMETHOD.

  METHOD downloadTemplate.

    DATA: lt_update  TYPE TABLE FOR UPDATE zi_t071_pohdr,
          lt_w3mime  TYPE STANDARD TABLE OF w3mime,
          lv_xstring TYPE xstring,
          lv_size    TYPE i.

    " Read file size from wwwparams
    SELECT SINGLE value
      FROM wwwparams
      WHERE relid = 'MI'
        AND objid = 'Z_PO_UPLOAD_TEMP'
        AND name  = 'filesize'
      INTO @DATA(lv_filesize_char).

    lv_size = CONV i( lv_filesize_char ).

    " Read the binary content directly from wwwdata
    CALL FUNCTION 'WWWDATA_IMPORT'
      EXPORTING
        key               = VALUE wwwdatatab( relid = 'MI'
                                              objid = 'Z_PO_UPLOAD_TEMP' )
      TABLES
        mime              = lt_w3mime
      EXCEPTIONS
        wrong_object_type = 1
        import_error      = 2
        OTHERS            = 3.

    IF sy-subrc <> 0 OR lt_w3mime IS INITIAL.
      APPEND VALUE #( %tky = keys[ 1 ]-%tky ) TO failed-head.
      APPEND VALUE #(
        %tky = keys[ 1 ]-%tky
        %msg = new_message_with_text(
                 severity = if_abap_behv_message=>severity-error
                 text     = 'Template Z_PO_UPLOAD_TEMPLATE not found in SMW0' )
      ) TO reported-head.
      RETURN.
    ENDIF.

    " Convert binary table to xstring with correct length
    CALL FUNCTION 'SCMS_BINARY_TO_XSTRING'
      EXPORTING
        input_length = lv_size
      IMPORTING
        buffer       = lv_xstring
      TABLES
        binary_tab   = lt_w3mime
      EXCEPTIONS
        failed       = 1
        OTHERS       = 2.

    IF sy-subrc <> 0 OR lv_xstring IS INITIAL.
      APPEND VALUE #( %tky = keys[ 1 ]-%tky ) TO failed-head.
      APPEND VALUE #(
        %tky = keys[ 1 ]-%tky
        %msg = new_message_with_text(
                 severity = if_abap_behv_message=>severity-error
                 text     = 'Failed to convert template binary content' )
      ) TO reported-head.
      RETURN.
    ENDIF.

    " Stuff bytes + filename + mimetype into the draft
    lt_update = VALUE #( FOR key IN keys (
                       %tky      = key-%tky
                       template  = lv_xstring
                       tempname  = |PO_Upload_Template.xlsx|
                       mimetype1 = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
                       %control  = VALUE #( template  = if_abap_behv=>mk-on
                                            tempname  = if_abap_behv=>mk-on
                                            mimetype1 = if_abap_behv=>mk-on ) ) ).

    MODIFY ENTITIES OF zi_t071_pohdr IN LOCAL MODE
      ENTITY Head
      UPDATE FROM lt_update
      REPORTED DATA(lt_update_reported)
      FAILED   DATA(lt_update_failed).

    READ ENTITIES OF zi_t071_pohdr IN LOCAL MODE
      ENTITY Head
      ALL FIELDS WITH CORRESPONDING #( keys )
      RESULT DATA(lt_result).

    result = VALUE #( FOR ls_result IN lt_result
                      ( %tky   = ls_result-%tky
                        %param = CORRESPONDING #( ls_result ) ) ).

  ENDMETHOD.
ENDCLASS.

CLASS lsc_zi_t071_pohdr IMPLEMENTATION.

  METHOD save_modified.

    " ---------- Head delete ----------
    IF delete-head IS NOT INITIAL.
      LOOP AT delete-head ASSIGNING FIELD-SYMBOL(<ls_del_hdr>).
        DELETE FROM zt071_pohdr WHERE uploadid = @<ls_del_hdr>-UploadId.
      ENDLOOP.
    ENDIF.

    " ---------- Items delete ----------
    IF delete-items IS NOT INITIAL.
      LOOP AT delete-items ASSIGNING FIELD-SYMBOL(<ls_del_item>).
        DELETE FROM zt071_porap
          WHERE uploadid = @<ls_del_item>-UploadId
            AND id       = @<ls_del_item>-Id.
      ENDLOOP.
    ENDIF.

    " ---------- Head create ----------
    IF create-head IS NOT INITIAL.
      READ ENTITIES OF zi_t071_pohdr IN LOCAL MODE
        ENTITY Head ALL FIELDS WITH CORRESPONDING #( create-head )
        RESULT DATA(lt_new_hdr).

      DATA lt_hdr_db TYPE TABLE OF zt071_pohdr.
      lt_hdr_db = CORRESPONDING #( lt_new_hdr
        MAPPING uploadid = UploadId filename = Filename
                mimetype = Mimetype attachment = Attachment ).

      IF lt_hdr_db IS NOT INITIAL.
        INSERT zt071_pohdr FROM TABLE lt_hdr_db.
      ENDIF.
    ENDIF.

    " ---------- Head update ----------
    IF update-head IS NOT INITIAL.
      READ ENTITIES OF zi_t071_pohdr IN LOCAL MODE
        ENTITY Head ALL FIELDS WITH CORRESPONDING #( update-head )
        RESULT DATA(lt_upd_hdr).

      DATA lt_hdr_upd_db TYPE TABLE OF zt071_pohdr.
      lt_hdr_upd_db = CORRESPONDING #( lt_upd_hdr
        MAPPING uploadid = UploadId filename = Filename
                mimetype = Mimetype attachment = Attachment ).

      IF lt_hdr_upd_db IS NOT INITIAL.
        MODIFY zt071_pohdr FROM TABLE lt_hdr_upd_db.
      ENDIF.
    ENDIF.

    " ---------- Items create ----------
    IF create-items IS NOT INITIAL.
      READ ENTITIES OF zi_t071_pohdr IN LOCAL MODE
        ENTITY Items ALL FIELDS WITH CORRESPONDING #( create-items )
        RESULT DATA(lt_new_items).

      DATA lt_items_db TYPE TABLE OF zt071_porap.
      lt_items_db = CORRESPONDING #( lt_new_items
        MAPPING
          uploadid    = UploadId
          id          = Id
          poid        = PoId
          ltype       = LType
          companycode = CompanyCode
          doctype     = DocType
          vendor      = Vendor
          purchorg    = PurchOrg
          purgroup    = PurGroup
          docdate     = DocDate
          item        = Item
          material    = Material
          plant       = Plant
          quantity    = Quantity
          unit        = Unit
          price       = Price
          ponumber    = PoNumber
      ).

      IF lt_items_db IS NOT INITIAL.
        INSERT zt071_porap FROM TABLE lt_items_db.

        CHECK lt_items_db IS NOT INITIAL.

        DATA(lt_groups) = lt_items_db.
        SORT lt_groups BY uploadid poid.
        DELETE ADJACENT DUPLICATES FROM lt_groups COMPARING uploadid poid.

        LOOP AT lt_groups ASSIGNING FIELD-SYMBOL(<ls_grp>).

          DATA ls_poheader  TYPE bapimepoheader.
          DATA ls_poheaderx TYPE bapimepoheaderx.
          CLEAR: ls_poheader, ls_poheaderx.

          ls_poheader-comp_code = <ls_grp>-companycode.
          ls_poheader-doc_type  = <ls_grp>-doctype.
          ls_poheader-vendor    = <ls_grp>-vendor.
          ls_poheader-purch_org = <ls_grp>-purchorg.
          ls_poheader-pur_group = <ls_grp>-purgroup.
          ls_poheader-doc_date  = <ls_grp>-docdate.
          ls_poheader-currency = 'INR'.

          ls_poheaderx-comp_code = abap_true.
          ls_poheaderx-doc_type  = abap_true.
          ls_poheaderx-vendor    = abap_true.
          ls_poheaderx-purch_org = abap_true.
          ls_poheaderx-pur_group = abap_true.
          ls_poheaderx-doc_date  = abap_true.
          ls_poheaderx-currency  = abap_true.

          DATA lt_poitem  TYPE TABLE OF bapimepoitem.
          DATA lt_poitemx TYPE TABLE OF bapimepoitemx.

          CLEAR: lt_poitem, lt_poitemx.

          LOOP AT lt_items_db ASSIGNING FIELD-SYMBOL(<ls_item_row>)
               WHERE uploadid = <ls_grp>-uploadid
                 AND poid     = <ls_grp>-poid.

            DATA ls_poitem  TYPE bapimepoitem.
            DATA ls_poitemx TYPE bapimepoitemx.

            CLEAR: ls_poitem, ls_poitemx.

            ls_poitem-po_item   = <ls_item_row>-item.
            ls_poitem-material  = <ls_item_row>-material.
            ls_poitem-plant     = <ls_item_row>-plant.
            ls_poitem-quantity  = <ls_item_row>-quantity.
            ls_poitem-po_unit   = <ls_item_row>-unit.
            ls_poitem-net_price = <ls_item_row>-price.

            ls_poitemx-po_item   = <ls_item_row>-item.
            ls_poitemx-po_itemx  = abap_true.
            ls_poitemx-material  = abap_true.
            ls_poitemx-plant     = abap_true.
            ls_poitemx-quantity  = abap_true.
            ls_poitemx-po_unit   = abap_true.
            ls_poitemx-net_price = abap_true.

            APPEND ls_poitem  TO lt_poitem.
            APPEND ls_poitemx TO lt_poitemx.

          ENDLOOP.

          DATA lt_return    TYPE TABLE OF bapiret2.
          DATA lv_po_number TYPE bapimepoheader-po_number.

          CALL FUNCTION 'BAPI_PO_CREATE1'
            EXPORTING
              poheader         = ls_poheader
              poheaderx        = ls_poheaderx
            IMPORTING
              exppurchaseorder = lv_po_number
            TABLES
              poitem           = lt_poitem
              poitemx          = lt_poitemx
              return           = lt_return.

          DATA(lv_success) = abap_true.

          LOOP AT lt_return ASSIGNING FIELD-SYMBOL(<ls_ret>)
               WHERE type CA 'EA'.
            lv_success = abap_false.
          ENDLOOP.

          IF lv_success = abap_true
             AND lv_po_number IS NOT INITIAL.

            UPDATE zt071_porap
              SET ponumber = @lv_po_number
              WHERE uploadid = @<ls_grp>-uploadid
                AND poid     = @<ls_grp>-poid.

          ENDIF.

        ENDLOOP.
      ENDIF.
    ENDIF.

    " ---------- Items update ----------
    IF update-items IS NOT INITIAL.
      READ ENTITIES OF zi_t071_pohdr IN LOCAL MODE
        ENTITY Items ALL FIELDS WITH CORRESPONDING #( update-items )
        RESULT DATA(lt_upd_items).

      DATA lt_items_upd_db TYPE TABLE OF zt071_porap.
      lt_items_upd_db = CORRESPONDING #( lt_upd_items
        MAPPING
          uploadid    = UploadId
          id          = Id
          poid        = PoId
          ltype       = LType
          companycode = CompanyCode
          doctype     = DocType
          vendor      = Vendor
          purchorg    = PurchOrg
          purgroup    = PurGroup
          docdate     = DocDate
          item        = Item
          material    = Material
          plant       = Plant
          quantity    = Quantity
          unit        = Unit
          price       = Price
          ponumber    = PoNumber
      ).

      IF lt_items_upd_db IS NOT INITIAL.
        MODIFY zt071_porap FROM TABLE lt_items_upd_db.
      ENDIF.
    ENDIF.

    " ---------- Now rows genuinely exist — run BAPI + update PO number ----------


  ENDMETHOD.

ENDCLASS.
