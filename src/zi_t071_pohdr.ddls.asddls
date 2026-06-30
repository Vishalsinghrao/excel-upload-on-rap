@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'parent table root cds'
@Metadata.ignorePropagatedAnnotations: true
define root view entity ZI_T071_POHDR
  as select from zt071_pohdr
  composition [0..*] of ZI_T071_POrap as _Items
{
  key uploadid           as UploadId,
      filename           as Filename,
      mimetype           as Mimetype,

      @Semantics.largeObject: {
        mimeType: 'Mimetype',
        fileName: 'Filename',
        acceptableMimeTypes: [
          'application/vnd.ms-excel',
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
        ],
        contentDispositionPreference: #ATTACHMENT
      }
      attachment         as Attachment,

      tempname           as Tempname,
      mimetype1          as Mimetype1,
      @Semantics.largeObject: {
        mimeType: 'Mimetype1',
        fileName: 'Tempname',
        acceptableMimeTypes: ['application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'],
        contentDispositionPreference: #ATTACHMENT
      }
      template           as Template,

      @Semantics.systemDateTime.localInstanceLastChangedAt: true
      locallastchangedat as LocalLastChangedAt,

      @Semantics.systemDateTime.lastChangedAt: true
      lastchangedat      as LastChangedAt,

      _Items
}
