{*******************************************************************************
  Unit: DX.Pdf.Form.Tests

  Part of DX Pdfium4D - Delphi Cross-Platform Wrapper für Pdfium
  https://github.com/omonien/DX-Pdfium4D

  Description:
    Tests for the form filling bindings (fpdf_formfill.h) and the form
    field accessors of fpdf_annot.h. They talk to the raw API on purpose,
    so they check the declarations in DX.Pdf.API directly:
    - form type detection
    - form fill environment init and exit, including the Release callback
    - annotation access with FORM_OnAfterLoadPage / FORM_OnBeforeClosePage
    - field type, flags, name and value (two-step UTF-16 buffers)
    - editing a text field and the Invalidate callback
    - FPDF_FFLDraw rendering the widgets

  Author: Olaf Monien
  Copyright (c) 2026 Olaf Monien
  License: MIT - see LICENSE file
*******************************************************************************}
unit DX.Pdf.Form.Tests;

interface

uses
  DUnitX.TestFramework,
  System.SysUtils,
  System.Math,
  DX.Pdf.API,
  DX.Pdf.Document,
  DX.Pdf.FormTestSupport;

{$M+}

type
  [TestFixture]
  TPdfFormTests = class
  private
    FPdfBytes: TBytes;
    FDocument: FPDF_DOCUMENT;
    FForm: FPDF_FORMHANDLE;
    FPage: FPDF_PAGE;
    // Lives in the test object, so its address stays stable while
    // PDFium holds the pointer
    FContext: TPdfFormContext;
    procedure LoadDocument(const ABytes: TBytes);
    procedure InitForm;
    procedure LoadPage;
    procedure ClosePage;
    procedure ExitForm;
    function GetAnnot(AIndex: Integer): FPDF_ANNOTATION;
    procedure FocusEditableFieldAndReplaceText(const AText: string);
  public
    [Setup]
    procedure Setup;
    [TearDown]
    procedure TearDown;

    // Form type
    [Test]
    procedure TestFormTypeIsAcroForm;
    [Test]
    procedure TestFormTypeIsNoneWithoutForm;

    // Form fill environment
    [Test]
    procedure TestInitWithVersion0ReturnsNil;
    [Test]
    procedure TestInitWithVersion1ReturnsHandle;
    [Test]
    procedure TestExitCallsReleaseOnce;
    [Test]
    procedure TestExitWithNilIsNoOp;

    // Annotations
    [Test]
    procedure TestAnnotCount;
    [Test]
    procedure TestGetAndCloseAnnots;
    [Test]
    procedure TestGetAnnotOutOfRangeReturnsNil;

    // Field properties
    [Test]
    procedure TestFieldTypeIsTextField;
    [Test]
    procedure TestReadOnlyFlag;
    [Test]
    procedure TestFieldNames;
    [Test]
    procedure TestFieldNameRequiredBufferSize;
    [Test]
    procedure TestFieldValueAscii;
    [Test]
    procedure TestFieldValueUnicode;
    [Test]
    procedure TestFieldValueRequiredBufferSize;

    // Editing
    [Test]
    procedure TestSetFocusedAnnot;
    [Test]
    procedure TestSelectAllTextOnFocusedField;
    [Test]
    procedure TestReplaceSelectionChangesValue;
    [Test]
    procedure TestForceToKillFocus;
    [Test]
    procedure TestInvalidateFiredAfterReplaceSelection;

    // Drawing
    [Test]
    procedure TestFFLDrawRendersWidgets;
  end;

implementation

{ TPdfFormTests }

procedure TPdfFormTests.Setup;
begin
  TPdfLibrary.Initialize;
  FDocument := nil;
  FForm := nil;
  FPage := nil;
  InitFormContext(FContext);
end;

procedure TPdfFormTests.TearDown;
begin
  // Order matters: page first, then the form handle, then the document
  ClosePage;
  ExitForm;
  if FDocument <> nil then
  begin
    FPDF_CloseDocument(FDocument);
    FDocument := nil;
  end;
  FPdfBytes := nil;
  TPdfLibrary.Finalize;
end;

procedure TPdfFormTests.LoadDocument(const ABytes: TBytes);
begin
  // FPDF_LoadMemDocument does not copy the buffer, keep it alive
  FPdfBytes := ABytes;
  FDocument := FPDF_LoadMemDocument(@FPdfBytes[0], Length(FPdfBytes), nil);
  Assert.IsTrue(FDocument <> nil, 'Generated PDF should load, error ' +
    IntToStr(FPDF_GetLastError));
end;

procedure TPdfFormTests.InitForm;
begin
  FForm := FPDFDOC_InitFormFillEnvironment(FDocument, @FContext.Info);
  Assert.IsTrue(FForm <> nil, 'Form fill environment should be created');
end;

procedure TPdfFormTests.LoadPage;
begin
  FPage := FPDF_LoadPage(FDocument, 0);
  Assert.IsTrue(FPage <> nil, 'Page 0 should load');
  if FForm <> nil then
    FORM_OnAfterLoadPage(FPage, FForm);
end;

procedure TPdfFormTests.ClosePage;
begin
  if FPage <> nil then
  begin
    if FForm <> nil then
      FORM_OnBeforeClosePage(FPage, FForm);
    FPDF_ClosePage(FPage);
    FPage := nil;
  end;
end;

procedure TPdfFormTests.ExitForm;
begin
  if FForm <> nil then
  begin
    FPDFDOC_ExitFormFillEnvironment(FForm);
    FForm := nil;
  end;
end;

function TPdfFormTests.GetAnnot(AIndex: Integer): FPDF_ANNOTATION;
begin
  Result := FPDFPage_GetAnnot(FPage, AIndex);
  Assert.IsTrue(Result <> nil, Format('Annotation %d should exist', [AIndex]));
end;

procedure TPdfFormTests.FocusEditableFieldAndReplaceText(const AText: string);
var
  LAnnot: FPDF_ANNOTATION;
begin
  LAnnot := GetAnnot(CEditableFieldIndex);
  try
    Assert.IsTrue(FPDF_BoolToBoolean(FORM_SetFocusedAnnot(FForm, LAnnot)),
      'FORM_SetFocusedAnnot should focus the editable field');
  finally
    FPDFPage_CloseAnnot(LAnnot);
  end;
  Assert.IsTrue(FPDF_BoolToBoolean(FORM_SelectAllText(FForm, FPage)),
    'FORM_SelectAllText should select the current text');
  FORM_ReplaceSelection(FForm, FPage, FPDF_WIDESTRING(PWideChar(AText)));
end;

{ Form type }

procedure TPdfFormTests.TestFormTypeIsAcroForm;
begin
  LoadDocument(CreateAcroFormPdfBytes);
  Assert.AreEqual(FORMTYPE_ACRO_FORM, FPDF_GetFormType(FDocument));
end;

procedure TPdfFormTests.TestFormTypeIsNoneWithoutForm;
begin
  LoadDocument(CreateNoFormPdfBytes);
  // FORMTYPE_NONE = 0
  Assert.AreEqual(0, FPDF_GetFormType(FDocument));
end;

{ Form fill environment }

procedure TPdfFormTests.TestInitWithVersion0ReturnsNil;
begin
  LoadDocument(CreateAcroFormPdfBytes);
  InitFormContext(FContext, 0);
  FForm := FPDFDOC_InitFormFillEnvironment(FDocument, @FContext.Info);
  Assert.IsTrue(FForm = nil, 'Version 0 must be rejected by PDFium');
  Assert.AreEqual(0, FContext.ReleaseCount, 'Release must not be called on a rejected init');
end;

procedure TPdfFormTests.TestInitWithVersion1ReturnsHandle;
begin
  LoadDocument(CreateAcroFormPdfBytes);
  InitForm;
  Assert.AreEqual(0, FContext.ReleaseCount, 'Release must not be called before exit');
end;

procedure TPdfFormTests.TestExitCallsReleaseOnce;
begin
  LoadDocument(CreateAcroFormPdfBytes);
  InitForm;
  LoadPage;
  ClosePage;
  ExitForm;
  Assert.AreEqual(1, FContext.ReleaseCount, 'Release should be called exactly once');
  Assert.IsTrue(FContext.ReleaseInfo = @FContext.Info,
    'Release should receive the FPDF_FORMFILLINFO pointer passed to init');
end;

procedure TPdfFormTests.TestExitWithNilIsNoOp;
begin
  FPDFDOC_ExitFormFillEnvironment(nil);
  Assert.Pass('FPDFDOC_ExitFormFillEnvironment(nil) returned');
end;

{ Annotations }

procedure TPdfFormTests.TestAnnotCount;
begin
  LoadDocument(CreateAcroFormPdfBytes);
  InitForm;
  LoadPage;
  Assert.AreEqual(CFormFieldCount, FPDFPage_GetAnnotCount(FPage));
end;

procedure TPdfFormTests.TestGetAndCloseAnnots;
var
  I: Integer;
  LAnnot: FPDF_ANNOTATION;
begin
  LoadDocument(CreateAcroFormPdfBytes);
  InitForm;
  LoadPage;
  for I := 0 to CFormFieldCount - 1 do
  begin
    LAnnot := GetAnnot(I);
    FPDFPage_CloseAnnot(LAnnot);
  end;
  // Closing a nil annotation is allowed by PDFium
  FPDFPage_CloseAnnot(nil);
end;

procedure TPdfFormTests.TestGetAnnotOutOfRangeReturnsNil;
begin
  LoadDocument(CreateAcroFormPdfBytes);
  InitForm;
  LoadPage;
  Assert.IsTrue(FPDFPage_GetAnnot(FPage, CFormFieldCount) = nil, 'Index = count must return nil');
  Assert.IsTrue(FPDFPage_GetAnnot(FPage, -1) = nil, 'Negative index must return nil');
end;

{ Field properties }

procedure TPdfFormTests.TestFieldTypeIsTextField;
var
  I: Integer;
  LAnnot: FPDF_ANNOTATION;
begin
  LoadDocument(CreateAcroFormPdfBytes);
  InitForm;
  LoadPage;
  for I := 0 to CFormFieldCount - 1 do
  begin
    LAnnot := GetAnnot(I);
    try
      Assert.AreEqual(FPDF_FORMFIELD_TEXTFIELD, FPDFAnnot_GetFormFieldType(FForm, LAnnot),
        Format('Field %d should be a text field', [I]));
    finally
      FPDFPage_CloseAnnot(LAnnot);
    end;
  end;
end;

procedure TPdfFormTests.TestReadOnlyFlag;
var
  LAnnot: FPDF_ANNOTATION;
begin
  LoadDocument(CreateAcroFormPdfBytes);
  InitForm;
  LoadPage;

  LAnnot := GetAnnot(CEditableFieldIndex);
  try
    Assert.AreEqual(0, FPDFAnnot_GetFormFieldFlags(FForm, LAnnot) and FPDF_FORMFLAG_READONLY,
      'Editable field must not be read-only');
  finally
    FPDFPage_CloseAnnot(LAnnot);
  end;

  LAnnot := GetAnnot(CReadOnlyFieldIndex);
  try
    Assert.AreEqual(FPDF_FORMFLAG_READONLY,
      FPDFAnnot_GetFormFieldFlags(FForm, LAnnot) and FPDF_FORMFLAG_READONLY,
      'Locked field must be read-only');
  finally
    FPDFPage_CloseAnnot(LAnnot);
  end;
end;

procedure TPdfFormTests.TestFieldNames;
var
  LAnnot: FPDF_ANNOTATION;
begin
  LoadDocument(CreateAcroFormPdfBytes);
  InitForm;
  LoadPage;

  LAnnot := GetAnnot(CEditableFieldIndex);
  try
    Assert.AreEqual(CEditableFieldName, ReadFormFieldName(FForm, LAnnot));
  finally
    FPDFPage_CloseAnnot(LAnnot);
  end;

  LAnnot := GetAnnot(CReadOnlyFieldIndex);
  try
    Assert.AreEqual(CReadOnlyFieldName, ReadFormFieldName(FForm, LAnnot));
  finally
    FPDFPage_CloseAnnot(LAnnot);
  end;
end;

procedure TPdfFormTests.TestFieldNameRequiredBufferSize;
var
  LAnnot: FPDF_ANNOTATION;
  LBytes: FPDF_DWORD;
begin
  LoadDocument(CreateAcroFormPdfBytes);
  InitForm;
  LoadPage;
  LAnnot := GetAnnot(CEditableFieldIndex);
  try
    ReadFormFieldName(FForm, LAnnot, LBytes);
    // UTF-16LE with terminator: (4 + 1) * 2 bytes
    Assert.AreEqual<UInt64>((Length(CEditableFieldName) + 1) * SizeOf(WideChar), LBytes);
  finally
    FPDFPage_CloseAnnot(LAnnot);
  end;
end;

procedure TPdfFormTests.TestFieldValueAscii;
var
  LAnnot: FPDF_ANNOTATION;
begin
  LoadDocument(CreateAcroFormPdfBytes);
  InitForm;
  LoadPage;
  LAnnot := GetAnnot(CEditableFieldIndex);
  try
    Assert.AreEqual(CEditableFieldValue, ReadFormFieldValue(FForm, LAnnot));
  finally
    FPDFPage_CloseAnnot(LAnnot);
  end;
end;

procedure TPdfFormTests.TestFieldValueUnicode;
var
  LAnnot: FPDF_ANNOTATION;
  LValue: string;
begin
  LoadDocument(CreateAcroFormPdfBytes);
  InitForm;
  LoadPage;
  LAnnot := GetAnnot(CReadOnlyFieldIndex);
  try
    LValue := ReadFormFieldValue(FForm, LAnnot);
    Assert.AreEqual(CReadOnlyFieldValue, LValue, 'Umlauts and the emoji must survive UTF-16');
    // The emoji is one surrogate pair, so 8 UTF-16 code units in total
    Assert.AreEqual(8, Length(LValue));
  finally
    FPDFPage_CloseAnnot(LAnnot);
  end;
end;

procedure TPdfFormTests.TestFieldValueRequiredBufferSize;
var
  LAnnot: FPDF_ANNOTATION;
  LBytes: FPDF_DWORD;
begin
  LoadDocument(CreateAcroFormPdfBytes);
  InitForm;
  LoadPage;
  LAnnot := GetAnnot(CReadOnlyFieldIndex);
  try
    ReadFormFieldValue(FForm, LAnnot, LBytes);
    Assert.AreEqual<UInt64>((Length(CReadOnlyFieldValue) + 1) * SizeOf(WideChar), LBytes);
  finally
    FPDFPage_CloseAnnot(LAnnot);
  end;
end;

{ Editing }

procedure TPdfFormTests.TestSetFocusedAnnot;
var
  LAnnot: FPDF_ANNOTATION;
begin
  LoadDocument(CreateAcroFormPdfBytes);
  InitForm;
  LoadPage;
  LAnnot := GetAnnot(CEditableFieldIndex);
  try
    Assert.IsTrue(FPDF_BoolToBoolean(FORM_SetFocusedAnnot(FForm, LAnnot)));
  finally
    FPDFPage_CloseAnnot(LAnnot);
  end;
end;

procedure TPdfFormTests.TestSelectAllTextOnFocusedField;
var
  LAnnot: FPDF_ANNOTATION;
begin
  LoadDocument(CreateAcroFormPdfBytes);
  InitForm;
  LoadPage;
  // Without a focused field there is nothing to select
  Assert.IsFalse(FPDF_BoolToBoolean(FORM_SelectAllText(FForm, FPage)),
    'SelectAllText without focus should fail');
  LAnnot := GetAnnot(CEditableFieldIndex);
  try
    FORM_SetFocusedAnnot(FForm, LAnnot);
  finally
    FPDFPage_CloseAnnot(LAnnot);
  end;
  Assert.IsTrue(FPDF_BoolToBoolean(FORM_SelectAllText(FForm, FPage)),
    'SelectAllText on the focused field should succeed');
end;

procedure TPdfFormTests.TestReplaceSelectionChangesValue;
var
  LAnnot: FPDF_ANNOTATION;
begin
  LoadDocument(CreateAcroFormPdfBytes);
  InitForm;
  LoadPage;
  FocusEditableFieldAndReplaceText(CEditedFieldValue);
  // Killing the focus commits the edit into the field value
  FORM_ForceToKillFocus(FForm);
  LAnnot := GetAnnot(CEditableFieldIndex);
  try
    Assert.AreEqual(CEditedFieldValue, ReadFormFieldValue(FForm, LAnnot));
  finally
    FPDFPage_CloseAnnot(LAnnot);
  end;
end;

procedure TPdfFormTests.TestForceToKillFocus;
var
  LAnnot: FPDF_ANNOTATION;
begin
  LoadDocument(CreateAcroFormPdfBytes);
  InitForm;
  LoadPage;
  LAnnot := GetAnnot(CEditableFieldIndex);
  try
    FORM_SetFocusedAnnot(FForm, LAnnot);
  finally
    FPDFPage_CloseAnnot(LAnnot);
  end;
  Assert.IsTrue(FPDF_BoolToBoolean(FORM_ForceToKillFocus(FForm)), 'Focused field should lose focus');
  // Focus is gone now, so selecting text has nothing to work on
  Assert.IsFalse(FPDF_BoolToBoolean(FORM_SelectAllText(FForm, FPage)),
    'SelectAllText after kill focus should fail');
end;

procedure TPdfFormTests.TestInvalidateFiredAfterReplaceSelection;
var
  LBefore: Integer;
  LLow, LHigh: Double;
  LDetails: string;
begin
  LoadDocument(CreateAcroFormPdfBytes);
  InitForm;
  LoadPage;
  LBefore := FContext.InvalidateCount;
  FocusEditableFieldAndReplaceText(CEditedFieldValue);
  Assert.IsTrue(FContext.InvalidateCount > LBefore, 'Editing should invalidate the widget');
  Assert.IsTrue(FContext.LastInvalidatePage = FPage, 'Invalidate should name the edited page');
  // The rectangle is in page coordinates. Note: PDFium fills it from an
  // FX_RECT, so the value passed as "top" is the lower y and "bottom" the
  // higher y (seen with PDFium 7483). Only the span is checked here.
  // Values off the page would point at a broken Double calling convention.
  LLow := Min(FContext.LastInvalidateTop, FContext.LastInvalidateBottom);
  LHigh := Max(FContext.LastInvalidateTop, FContext.LastInvalidateBottom);
  LDetails := Format('left %g, top %g, right %g, bottom %g', [FContext.LastInvalidateLeft,
    FContext.LastInvalidateTop, FContext.LastInvalidateRight, FContext.LastInvalidateBottom]);
  Assert.IsTrue((FContext.LastInvalidateLeft >= 0) and (FContext.LastInvalidateRight <= CFormPageWidth),
    'Invalidate x range off the page: ' + LDetails);
  Assert.IsTrue((LLow >= 0) and (LHigh <= CFormPageHeight), 'Invalidate y range off the page: ' + LDetails);
  Assert.IsTrue(FContext.LastInvalidateLeft < FContext.LastInvalidateRight, 'Empty x range: ' + LDetails);
  Assert.IsTrue(LLow < LHigh, 'Empty y range: ' + LDetails);
  // The editable widget sits at y 140..170, so the range has to touch it
  Assert.IsTrue((LLow <= 170) and (LHigh >= 140), 'Invalidate misses the edited widget: ' + LDetails);
end;

{ Drawing }

procedure TPdfFormTests.TestFFLDrawRendersWidgets;
var
  LBitmap: FPDF_BITMAP;
  LBefore, LAfter: Integer;
begin
  LoadDocument(CreateAcroFormPdfBytes);
  InitForm;
  LoadPage;
  LBitmap := FPDFBitmap_Create(CFormPageWidth, CFormPageHeight, 0);
  Assert.IsTrue(LBitmap <> nil, 'Should create bitmap');
  try
    FPDFBitmap_FillRect(LBitmap, 0, 0, CFormPageWidth, CFormPageHeight, $FFFFFFFF);
    // Page content is empty and annotations are not requested (flags 0),
    // so the page itself stays white
    FPDF_RenderPageBitmap(LBitmap, FPage, 0, 0, CFormPageWidth, CFormPageHeight, 0, 0);
    LBefore := CountNonWhitePixels(LBitmap);
    FPDF_FFLDraw(FForm, LBitmap, FPage, 0, 0, CFormPageWidth, CFormPageHeight, 0, 0);
    LAfter := CountNonWhitePixels(LBitmap);
    Assert.AreEqual(0, LBefore, 'Page without FFLDraw should be white');
    // Each widget covers 260 x 30 points; allow for anti-aliasing at the edges
    Assert.IsTrue(LAfter > 2 * 250 * 25,
      Format('FFLDraw should paint both widgets, got %d non-white pixels', [LAfter]));
  finally
    FPDFBitmap_Destroy(LBitmap);
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TPdfFormTests);

end.
