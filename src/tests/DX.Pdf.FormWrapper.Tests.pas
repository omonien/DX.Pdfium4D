{*******************************************************************************
  Unit: DX.Pdf.FormWrapper.Tests

  Part of DX Pdfium4D - Delphi Cross-Platform Wrapper für Pdfium
  https://github.com/omonien/DX-Pdfium4D

  Description:
    Tests for the form wrapper classes in DX.Pdf.Document (TPdfForm,
    TPdfFormField and the form members of TPdfDocument and TPdfPage):
    - lifetime of the form environment and the page registration
    - field enumeration, type, flags, rect and lookup by name
    - reading and writing values, including UTF-16 surrogate pairs
    - OnChange and OnInvalidate events
    - drawing the widgets with TPdfPage.DrawFormFields

  Author: Olaf Monien
  Copyright (c) 2026 Olaf Monien
  License: MIT - see LICENSE file
*******************************************************************************}
unit DX.Pdf.FormWrapper.Tests;

interface

uses
  DUnitX.TestFramework,
  System.SysUtils,
  System.Classes,
  System.Types,
  DX.Pdf.API,
  DX.Pdf.Document,
  DX.Pdf.FormTestSupport;

{$M+}

type
  [TestFixture]
  TPdfFormWrapperTests = class
  private
    FDocument: TPdfDocument;
    FChangeCount: Integer;
    FInvalidateCount: Integer;
    FLastInvalidatePage: TPdfPage;
    FLastInvalidateRect: TRectF;
    procedure LoadBytes(const ABytes: TBytes);
    procedure LoadAcroForm;
    function EditableField: TPdfFormField;
    function ReadOnlyField: TPdfFormField;
    procedure HandleChange(ASender: TObject);
    procedure HandleInvalidate(ASender: TObject; APage: TPdfPage; const ARect: TRectF);
    function RenderPage(APage: TPdfPage; ADrawFormFields: Boolean): TBytes;
    function CountNonWhite(const APixels: TBytes): Integer;
  public
    [Setup]
    procedure Setup;
    [TearDown]
    procedure TearDown;

    // Form type and lifetime
    [Test]
    procedure TestFormTypeAcroForm;
    [Test]
    procedure TestFormTypeNoneWithoutForm;
    [Test]
    procedure TestFormTypeNoneWithoutDocument;
    [Test]
    procedure TestFormWithoutDocumentRaises;
    [Test]
    procedure TestFormCreatedOnDemand;
    [Test]
    procedure TestCloseFreesForm;
    [Test]
    procedure TestReloadAfterClose;
    [Test]
    procedure TestCachedPageBeforeForm;
    [Test]
    procedure TestUncachedPage;
    [Test]
    procedure TestNoFormDocumentHasNoFields;

    // Enumeration
    [Test]
    procedure TestFieldCount;
    [Test]
    procedure TestFieldNamesAndTypes;
    [Test]
    procedure TestFieldFlags;
    [Test]
    procedure TestFieldRect;
    [Test]
    procedure TestFindFormField;
    [Test]
    procedure TestFieldIndexOutOfRangeRaises;

    // Values
    [Test]
    procedure TestReadValueAscii;
    [Test]
    procedure TestReadValueUnicode;
    [Test]
    procedure TestSetValueAscii;
    [Test]
    procedure TestSetValueUnicode;
    [Test]
    procedure TestSetValueEmpty;
    [Test]
    procedure TestSetValueReadOnlyRaises;

    // Events
    [Test]
    procedure TestSetValueFiresOnChange;
    [Test]
    procedure TestSetValueFiresOnInvalidate;

    // Drawing
    [Test]
    procedure TestDrawFormFieldsPaintsWidgets;
    [Test]
    procedure TestDrawFormFieldsDisabled;
    [Test]
    procedure TestDrawFormFieldsShowsNewValue;
  end;

implementation

{ TPdfFormWrapperTests }

procedure TPdfFormWrapperTests.Setup;
begin
  FDocument := TPdfDocument.Create;
  FChangeCount := 0;
  FInvalidateCount := 0;
  FLastInvalidatePage := nil;
  FLastInvalidateRect := TRectF.Empty;
end;

procedure TPdfFormWrapperTests.TearDown;
begin
  FreeAndNil(FDocument);
end;

procedure TPdfFormWrapperTests.LoadBytes(const ABytes: TBytes);
begin
  FDocument.LoadFromStream(TBytesStream.Create(ABytes), True);
end;

procedure TPdfFormWrapperTests.LoadAcroForm;
begin
  LoadBytes(CreateAcroFormPdfBytes);
end;

function TPdfFormWrapperTests.EditableField: TPdfFormField;
begin
  Result := FDocument.Pages[0].FormFields[CEditableFieldIndex];
end;

function TPdfFormWrapperTests.ReadOnlyField: TPdfFormField;
begin
  Result := FDocument.Pages[0].FormFields[CReadOnlyFieldIndex];
end;

procedure TPdfFormWrapperTests.HandleChange(ASender: TObject);
begin
  Inc(FChangeCount);
end;

procedure TPdfFormWrapperTests.HandleInvalidate(ASender: TObject; APage: TPdfPage; const ARect: TRectF);
begin
  Inc(FInvalidateCount);
  FLastInvalidatePage := APage;
  FLastInvalidateRect := ARect;
end;

// Renders like the FMX and VCL renderers do and returns the BGRA pixels
function TPdfFormWrapperTests.RenderPage(APage: TPdfPage; ADrawFormFields: Boolean): TBytes;
var
  LBitmap: FPDF_BITMAP;
  LY: Integer;
  LSrc: PByte;
  LRowBytes: Integer;
begin
  LBitmap := FPDFBitmap_Create(CFormPageWidth, CFormPageHeight, 1);
  Assert.IsTrue(LBitmap <> nil, 'Should create bitmap');
  try
    FPDFBitmap_FillRect(LBitmap, 0, 0, CFormPageWidth, CFormPageHeight, $FFFFFFFF);
    // Page content is empty, so every non-white pixel comes from a widget
    FPDF_RenderPageBitmap(LBitmap, APage.Handle, 0, 0, CFormPageWidth, CFormPageHeight, FPDF_ROTATE_0, 0);
    if ADrawFormFields then
      APage.DrawFormFields(LBitmap, 0, 0, CFormPageWidth, CFormPageHeight, FPDF_ROTATE_0, 0);
    LRowBytes := CFormPageWidth * 4;
    SetLength(Result, LRowBytes * CFormPageHeight);
    LSrc := FPDFBitmap_GetBuffer(LBitmap);
    for LY := 0 to CFormPageHeight - 1 do
    begin
      Move(LSrc^, Result[LY * LRowBytes], LRowBytes);
      Inc(LSrc, FPDFBitmap_GetStride(LBitmap));
    end;
  finally
    FPDFBitmap_Destroy(LBitmap);
  end;
end;

function TPdfFormWrapperTests.CountNonWhite(const APixels: TBytes): Integer;
var
  I: Integer;
begin
  Result := 0;
  I := 0;
  while I + 2 < Length(APixels) do
  begin
    if (APixels[I] <> $FF) or (APixels[I + 1] <> $FF) or (APixels[I + 2] <> $FF) then
      Inc(Result);
    Inc(I, 4);
  end;
end;

{ Form type and lifetime }

procedure TPdfFormWrapperTests.TestFormTypeAcroForm;
begin
  LoadAcroForm;
  Assert.AreEqual(Ord(pftAcroForm), Ord(FDocument.FormType));
  Assert.IsTrue(FDocument.HasForm, 'HasForm');
end;

procedure TPdfFormWrapperTests.TestFormTypeNoneWithoutForm;
begin
  LoadBytes(CreateNoFormPdfBytes);
  Assert.AreEqual(Ord(pftNone), Ord(FDocument.FormType));
  Assert.IsFalse(FDocument.HasForm, 'HasForm');
end;

procedure TPdfFormWrapperTests.TestFormTypeNoneWithoutDocument;
begin
  Assert.AreEqual(Ord(pftNone), Ord(FDocument.FormType));
  Assert.IsFalse(FDocument.IsFormActive, 'IsFormActive');
end;

procedure TPdfFormWrapperTests.TestFormWithoutDocumentRaises;
begin
  Assert.WillRaise(
    procedure
    begin
      Assert.IsNotNull(FDocument.Form);
    end, EPdfFormException);
end;

procedure TPdfFormWrapperTests.TestFormCreatedOnDemand;
var
  LForm: TPdfForm;
begin
  LoadAcroForm;
  Assert.IsFalse(FDocument.IsFormActive, 'Loading must not create the form');
  LForm := FDocument.Form;
  Assert.IsNotNull(LForm);
  Assert.IsTrue(LForm.Handle <> nil, 'Form handle');
  Assert.IsTrue(LForm.Document = FDocument, 'Form.Document');
  Assert.IsTrue(FDocument.IsFormActive, 'IsFormActive');
  Assert.IsTrue(FDocument.Form = LForm, 'Form must be created only once');
end;

procedure TPdfFormWrapperTests.TestCloseFreesForm;
begin
  LoadAcroForm;
  Assert.AreEqual(CFormFieldCount, FDocument.Pages[0].FormFieldCount);
  FDocument.Close;
  Assert.IsFalse(FDocument.IsFormActive, 'Close must free the form');
  Assert.IsFalse(FDocument.IsLoaded, 'IsLoaded');
end;

procedure TPdfFormWrapperTests.TestReloadAfterClose;
begin
  LoadAcroForm;
  EditableField.Value := 'First';
  // LoadFromStream closes the previous document, form included
  LoadAcroForm;
  Assert.IsFalse(FDocument.IsFormActive, 'Reload must start without a form');
  Assert.AreEqual(CEditableFieldValue, EditableField.Value);
end;

procedure TPdfFormWrapperTests.TestCachedPageBeforeForm;
var
  LPage: TPdfPage;
begin
  LoadAcroForm;
  LPage := FDocument.Pages[0];
  Assert.IsFalse(FDocument.IsFormActive, 'Page access alone must not create the form');
  Assert.IsNotNull(FDocument.Form);
  Assert.AreEqual(CFormFieldCount, LPage.FormFieldCount);
  Assert.AreEqual(CEditableFieldName, LPage.FormFields[CEditableFieldIndex].Name);
end;

procedure TPdfFormWrapperTests.TestUncachedPage;
var
  LPage: TPdfPage;
begin
  LoadAcroForm;
  Assert.IsNotNull(FDocument.Form);
  LPage := FDocument.GetPageByIndex(0);
  try
    Assert.AreEqual(CFormFieldCount, LPage.FormFieldCount);
    Assert.AreEqual(CEditableFieldValue, LPage.FormFields[CEditableFieldIndex].Value);
  finally
    LPage.Free;
  end;
  // The cached page and the form must still work after the uncached page
  // has been unregistered
  Assert.AreEqual(CEditableFieldValue, EditableField.Value);
  EditableField.Value := 'After';
  Assert.AreEqual('After', EditableField.Value);
end;

procedure TPdfFormWrapperTests.TestNoFormDocumentHasNoFields;
begin
  LoadBytes(CreateNoFormPdfBytes);
  Assert.AreEqual(0, FDocument.Pages[0].FormFieldCount);
  Assert.IsNull(FDocument.Pages[0].FindFormField(CEditableFieldName));
end;

{ Enumeration }

procedure TPdfFormWrapperTests.TestFieldCount;
begin
  LoadAcroForm;
  Assert.AreEqual(CFormFieldCount, FDocument.Pages[0].FormFieldCount);
end;

procedure TPdfFormWrapperTests.TestFieldNamesAndTypes;
begin
  LoadAcroForm;
  Assert.AreEqual(CEditableFieldName, EditableField.Name);
  Assert.AreEqual(CReadOnlyFieldName, ReadOnlyField.Name);
  Assert.AreEqual(Ord(fftTextField), Ord(EditableField.FieldType));
  Assert.AreEqual(Ord(fftTextField), Ord(ReadOnlyField.FieldType));
  Assert.AreEqual(CEditableFieldIndex, EditableField.AnnotIndex);
  Assert.IsTrue(EditableField.Page = FDocument.Pages[0], 'Field.Page');
  Assert.IsTrue(EditableField.Handle <> nil, 'Field.Handle');
end;

procedure TPdfFormWrapperTests.TestFieldFlags;
begin
  LoadAcroForm;
  Assert.IsFalse(EditableField.IsReadOnly, 'Editable field');
  Assert.IsFalse(EditableField.IsRequired, 'Editable field required');
  Assert.IsTrue(ReadOnlyField.IsReadOnly, 'Read-only field');
  Assert.AreEqual(FPDF_FORMFLAG_READONLY, ReadOnlyField.Flags and FPDF_FORMFLAG_READONLY);
end;

procedure TPdfFormWrapperTests.TestFieldRect;
var
  LRect: TRectF;
begin
  LoadAcroForm;
  // /Rect [20 140 280 170]; Top holds the larger y
  LRect := EditableField.Rect;
  Assert.AreEqual(20.0, Double(LRect.Left), 0.01, 'Left');
  Assert.AreEqual(280.0, Double(LRect.Right), 0.01, 'Right');
  Assert.AreEqual(170.0, Double(LRect.Top), 0.01, 'Top');
  Assert.AreEqual(140.0, Double(LRect.Bottom), 0.01, 'Bottom');
end;

procedure TPdfFormWrapperTests.TestFindFormField;
var
  LField: TPdfFormField;
begin
  LoadAcroForm;
  LField := FDocument.Pages[0].FindFormField(CReadOnlyFieldName);
  Assert.IsTrue(LField = ReadOnlyField, 'Should find the read-only field');
  Assert.IsNull(FDocument.Pages[0].FindFormField('DoesNotExist'));
end;

procedure TPdfFormWrapperTests.TestFieldIndexOutOfRangeRaises;
begin
  LoadAcroForm;
  Assert.WillRaise(
    procedure
    begin
      Assert.IsNotNull(FDocument.Pages[0].FormFields[CFormFieldCount]);
    end, EPdfFormException);
  Assert.WillRaise(
    procedure
    begin
      Assert.IsNotNull(FDocument.Pages[0].FormFields[-1]);
    end, EPdfFormException);
end;

{ Values }

procedure TPdfFormWrapperTests.TestReadValueAscii;
begin
  LoadAcroForm;
  Assert.AreEqual(CEditableFieldValue, EditableField.Value);
end;

procedure TPdfFormWrapperTests.TestReadValueUnicode;
begin
  LoadAcroForm;
  // Includes a surrogate pair, reading works on all platforms
  Assert.AreEqual(CReadOnlyFieldValue, ReadOnlyField.Value);
end;

procedure TPdfFormWrapperTests.TestSetValueAscii;
begin
  LoadAcroForm;
  EditableField.Value := 'World';
  Assert.AreEqual('World', EditableField.Value);
end;

procedure TPdfFormWrapperTests.TestSetValueUnicode;
const
  // PDFium truncates non-BMP characters on Apple platforms (see
  // TPdfFormField.Value); U+1F680 ends up as U+F680
  CAppleEditedValue = 'Neu '#$00E4#$00F6#$00FC' '#$F680;
begin
  LoadAcroForm;
  EditableField.Value := CEditedFieldValue;
{$IFDEF MACOS}
  Assert.AreEqual(CAppleEditedValue, EditableField.Value);
{$ELSE}
  Assert.AreEqual(CEditedFieldValue, EditableField.Value);
{$ENDIF}
end;

procedure TPdfFormWrapperTests.TestSetValueEmpty;
begin
  LoadAcroForm;
  EditableField.Value := '';
  Assert.AreEqual('', EditableField.Value);
  EditableField.Value := 'Again';
  Assert.AreEqual('Again', EditableField.Value);
end;

procedure TPdfFormWrapperTests.TestSetValueReadOnlyRaises;
begin
  LoadAcroForm;
  Assert.WillRaise(
    procedure
    begin
      ReadOnlyField.Value := 'Nope';
    end, EPdfFormException);
  Assert.AreEqual(CReadOnlyFieldValue, ReadOnlyField.Value);
end;

{ Events }

procedure TPdfFormWrapperTests.TestSetValueFiresOnChange;
begin
  LoadAcroForm;
  FDocument.Form.OnChange := HandleChange;
  EditableField.Value := 'Changed';
  Assert.IsTrue(FChangeCount > 0, 'OnChange should fire');
end;

procedure TPdfFormWrapperTests.TestSetValueFiresOnInvalidate;
var
  LDetails: string;
begin
  LoadAcroForm;
  FDocument.Form.OnInvalidate := HandleInvalidate;
  EditableField.Value := 'Changed';
  Assert.IsTrue(FInvalidateCount > 0, 'OnInvalidate should fire');
  Assert.IsTrue(FLastInvalidatePage = FDocument.Pages[0], 'Invalidate should name the page');
  LDetails := Format('L=%.2f T=%.2f R=%.2f B=%.2f', [FLastInvalidateRect.Left,
    FLastInvalidateRect.Top, FLastInvalidateRect.Right, FLastInvalidateRect.Bottom]);
  // Normalized: Top is the larger y, Left the smaller x
  Assert.IsTrue(FLastInvalidateRect.Top > FLastInvalidateRect.Bottom, 'Top > Bottom: ' + LDetails);
  Assert.IsTrue(FLastInvalidateRect.Right > FLastInvalidateRect.Left, 'Right > Left: ' + LDetails);
  // The editable widget sits at y 140..170
  Assert.IsTrue((FLastInvalidateRect.Bottom <= 170) and (FLastInvalidateRect.Top >= 140),
    'Invalidate misses the edited widget: ' + LDetails);
end;

{ Drawing }

procedure TPdfFormWrapperTests.TestDrawFormFieldsPaintsWidgets;
var
  LPage: TPdfPage;
  LCount: Integer;
begin
  LoadAcroForm;
  LPage := FDocument.Pages[0];
  Assert.AreEqual(0, CountNonWhite(RenderPage(LPage, False)), 'Page alone should be white');
  LCount := CountNonWhite(RenderPage(LPage, True));
  // Each widget covers 260 x 30 points; allow for anti-aliasing at the edges
  Assert.IsTrue(LCount > 2 * 250 * 25, Format('Both widgets should be drawn, got %d pixels', [LCount]));
  Assert.IsTrue(FDocument.IsFormActive, 'Drawing should create the form on demand');
end;

procedure TPdfFormWrapperTests.TestDrawFormFieldsDisabled;
begin
  LoadAcroForm;
  FDocument.RenderFormFields := False;
  Assert.AreEqual(0, CountNonWhite(RenderPage(FDocument.Pages[0], True)));
  Assert.IsFalse(FDocument.IsFormActive, 'Disabled drawing must not create the form');
end;

procedure TPdfFormWrapperTests.TestDrawFormFieldsShowsNewValue;
var
  LBefore, LAfter: TBytes;
begin
  LoadAcroForm;
  LBefore := RenderPage(FDocument.Pages[0], True);
  EditableField.Value := 'A much longer text than before';
  LAfter := RenderPage(FDocument.Pages[0], True);
  Assert.AreEqual(Length(LBefore), Length(LAfter));
  Assert.IsFalse(CompareMem(@LBefore[0], @LAfter[0], Length(LBefore)),
    'Rendering should change after editing the field');
end;

initialization
  TDUnitX.RegisterTestFixture(TPdfFormWrapperTests);

end.
