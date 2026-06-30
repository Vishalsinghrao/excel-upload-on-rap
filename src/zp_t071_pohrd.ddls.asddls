@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'projection view for parent table'
@Metadata.ignorePropagatedAnnotations: true
@Metadata.allowExtensions: true
define root view entity zp_t071_pohrd as projection on ZI_T071_POHDR
{
  key UploadId,
      Filename,
      Mimetype,
       @Semantics.largeObject: {
        mimeType: 'Mimetype',
        fileName: 'Filename',
        acceptableMimeTypes: [
          'application/vnd.ms-excel',
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
        ],
        contentDispositionPreference: #ATTACHMENT
      }
      Attachment,
      
      Tempname,
      Mimetype1,
      @Semantics.largeObject: {
        mimeType: 'Mimetype1',
        fileName: 'Tempname',
        acceptableMimeTypes: ['application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'],
        contentDispositionPreference: #ATTACHMENT
      }
      Template,
      LocalLastChangedAt,
      LastChangedAt,
      _Items : redirected to composition child zp_t071_po
}
