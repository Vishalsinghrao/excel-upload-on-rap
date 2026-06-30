@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'projection view for parent table'
@Metadata.ignorePropagatedAnnotations: true
@Metadata.allowExtensions: true
define view entity zp_t071_po
  as projection on ZI_T071_POrap
{
  key UploadId,
  key Id,
      POID,
      LType,
      CompanyCode,
      DocType,
      Vendor,
      PurchOrg,
      PurGroup,
      DocDate,
      Item,
      Material,
      Plant,
      @Semantics.quantity.unitOfMeasure: 'Unit'
      Quantity,
      Unit,
      @Semantics.amount.currencyCode: 'Currency'
      Price,
      Currency,
      PoNumber,
      _Header : redirected to parent zp_t071_pohrd
}
