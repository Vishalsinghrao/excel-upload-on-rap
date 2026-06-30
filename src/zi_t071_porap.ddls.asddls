@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'po table interface'
@Metadata.ignorePropagatedAnnotations: true
define view entity ZI_T071_POrap
  as select from zt071_porap
  association to parent ZI_T071_POHDR as _Header on $projection.UploadId = _Header.UploadId
{
  key uploadid    as UploadId,
  key id           as Id,
      poid        as POID,
      ltype       as LType,
      companycode as CompanyCode,
      doctype     as DocType,
      vendor       as Vendor,
      purchorg    as PurchOrg,
      purgroup    as PurGroup,
      docdate     as DocDate,
      item         as Item,
      material     as Material,
      plant        as Plant,
      @Semantics.quantity.unitOfMeasure: 'unit'
      quantity     as Quantity,
      unit         as Unit,
      @Semantics.amount.currencyCode: 'currency'
      price        as Price,
      currency     as Currency,
      ponumber    as PoNumber,
      _Header

}
