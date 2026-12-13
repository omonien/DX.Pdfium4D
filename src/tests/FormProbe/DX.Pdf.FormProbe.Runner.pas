{*******************************************************************************
  Unit: DX.Pdf.FormProbe.Runner

  Part of DX Pdfium4D - Delphi Cross-Platform Wrapper für Pdfium
  https://github.com/omonien/DX-Pdfium4D

  Description:
    Runs the form filling sequence against the real PDFium binary of the
    platform and reports OK or FAIL per step. Meant for devices where the
    DUnitX runner is not practical (iPhone, iPad). The interesting part on
    ARM64 is the callback path: PDFium calls back into Delphi with pointer,
    Integer and Double arguments (Invalidate, SetTimer, KillTimer, Release),
    and the probe checks that those values arrive intact.
    A second part runs the same document through the wrapper classes of
    DX.Pdf.Document (TPdfForm, TPdfFormField), including check boxes,
    choice fields and saving.

  Author: Olaf Monien
  Copyright (c) 2026 Olaf Monien
  License: MIT - see LICENSE file
*******************************************************************************}
unit DX.Pdf.FormProbe.Runner;

interface

uses
  System.SysUtils;

type
  TProbeLogProc = reference to procedure(const AMessage: string);

/// <summary>
///   Runs all probe steps. Every step is logged as "OK" or "FAIL", the last
///   line is "PROBE RESULT: PASS" or "PROBE RESULT: FAIL". Returns True when
///   every step passed.
/// </summary>
function RunFormProbe(const ALog: TProbeLogProc): Boolean;

implementation

uses
  System.Classes,
  System.Math,
  DX.Pdf.API,
  DX.Pdf.Document,
  DX.Pdf.FormTestSupport;

type
  EProbeStop = class(Exception);

var
  // Global, so the address PDFium keeps stays valid for the whole run
  GContext: TPdfFormContext;

function HexOf(const AValue: string): string;
var
  LIndex: Integer;
begin
  Result := '';
  for LIndex := 1 to Length(AValue) do
    Result := Result + IntToHex(Ord(AValue[LIndex]), 4) + ' ';
end;

function RunFormProbe(const ALog: TProbeLogProc): Boolean;
var
  LPassed, LFailed: Integer;
  LBytes: TBytes;
  LDocument: FPDF_DOCUMENT;
  LForm: FPDF_FORMHANDLE;
  LPage: FPDF_PAGE;
  LAnnot: FPDF_ANNOTATION;
  LBitmap: FPDF_BITMAP;
  LRequired: FPDF_DWORD;
  LValue: string;
  LBefore, LAfter: Integer;
  LLow, LHigh: Double;
  LPdfDocument: TPdfDocument;
  LField: TPdfFormField;
  LSaved: TBytesStream;

  function Check(const AStep: string; ACondition: Boolean; const ADetails: string = ''): Boolean;
  var
    LLine: string;
  begin
    if ACondition then
    begin
      Inc(LPassed);
      LLine := 'OK   ' + AStep;
    end
    else
    begin
      Inc(LFailed);
      LLine := 'FAIL ' + AStep;
    end;
    if ADetails <> '' then
      LLine := LLine + ' (' + ADetails + ')';
    ALog(LLine);
    Result := ACondition;
  end;

  procedure Info(const AText: string);
  begin
    ALog('     ' + AText);
  end;

begin
  LPassed := 0;
  LFailed := 0;
  LDocument := nil;
  LForm := nil;
  LPage := nil;

  ALog('DX Pdfium4D form probe');
  Info(TOSVersion.ToString);
  Info(Format('Pointer size %d, FPDF_DWORD size %d', [SizeOf(Pointer), SizeOf(FPDF_DWORD)]));

  // Keeps PDFium initialized for both parts; the wrapper classes use the
  // same reference count
  TPdfLibrary.Initialize;
  try
    // ABI layout of the records PDFium reads
    Check('SizeOf(FPDF_SYSTEMTIME) = 16', SizeOf(FPDF_SYSTEMTIME) = 16,
      IntToStr(SizeOf(FPDF_SYSTEMTIME)));
    Check('SizeOf(FPDF_FORMFILLINFO) = 17 pointer slots',
      SizeOf(FPDF_FORMFILLINFO) = 17 * SizeOf(Pointer), IntToStr(SizeOf(FPDF_FORMFILLINFO)));

    try
      LBytes := CreateAcroFormPdfBytes;
      LDocument := FPDF_LoadMemDocument(@LBytes[0], Length(LBytes), nil);
      if not Check('FPDF_LoadMemDocument', LDocument <> nil, 'error ' + IntToStr(FPDF_GetLastError)) then
        raise EProbeStop.Create('later steps depend on this one');

      Check('FPDF_GetFormType = FORMTYPE_ACRO_FORM', FPDF_GetFormType(LDocument) = FORMTYPE_ACRO_FORM,
        IntToStr(FPDF_GetFormType(LDocument)));

      // Version 0 must be refused
      InitFormContext(GContext, 0);
      LForm := FPDFDOC_InitFormFillEnvironment(LDocument, @GContext.Info);
      Check('Init with Version 0 returns nil', LForm = nil);
      if LForm <> nil then
        FPDFDOC_ExitFormFillEnvironment(LForm);

      // Version 1 with the recording callbacks
      InitFormContext(GContext, 1);
      LForm := FPDFDOC_InitFormFillEnvironment(LDocument, @GContext.Info);
      if not Check('Init with Version 1 returns a handle', LForm <> nil) then
        raise EProbeStop.Create('later steps depend on this one');

      LPage := FPDF_LoadPage(LDocument, 0);
      if not Check('FPDF_LoadPage', LPage <> nil) then
        raise EProbeStop.Create('later steps depend on this one');
      FORM_OnAfterLoadPage(LPage, LForm);

      Check('FPDFPage_GetAnnotCount = 2', FPDFPage_GetAnnotCount(LPage) = CFormFieldCount,
        IntToStr(FPDFPage_GetAnnotCount(LPage)));
      Check('FPDFPage_GetAnnot out of range = nil', FPDFPage_GetAnnot(LPage, CFormFieldCount) = nil);

      // Editable field
      LAnnot := FPDFPage_GetAnnot(LPage, CEditableFieldIndex);
      if Check('FPDFPage_GetAnnot(0)', LAnnot <> nil) then
      try
        Check('Field 0 type = FPDF_FORMFIELD_TEXTFIELD',
          FPDFAnnot_GetFormFieldType(LForm, LAnnot) = FPDF_FORMFIELD_TEXTFIELD);
        Check('Field 0 not read-only',
          FPDFAnnot_GetFormFieldFlags(LForm, LAnnot) and FPDF_FORMFLAG_READONLY = 0);
        LValue := ReadFormFieldName(LForm, LAnnot, LRequired);
        Check('Field 0 name', LValue = CEditableFieldName, LValue);
        Check('Field 0 name buffer size', LRequired = FPDF_DWORD((Length(CEditableFieldName) + 1) * 2),
          UIntToStr(LRequired));
        LValue := ReadFormFieldValue(LForm, LAnnot);
        Check('Field 0 value', LValue = CEditableFieldValue, LValue);
      finally
        FPDFPage_CloseAnnot(LAnnot);
      end;

      // Read-only field with umlauts and an emoji
      LAnnot := FPDFPage_GetAnnot(LPage, CReadOnlyFieldIndex);
      if Check('FPDFPage_GetAnnot(1)', LAnnot <> nil) then
      try
        Check('Field 1 read-only',
          FPDFAnnot_GetFormFieldFlags(LForm, LAnnot) and FPDF_FORMFLAG_READONLY <> 0);
        LValue := ReadFormFieldName(LForm, LAnnot);
        Check('Field 1 name', LValue = CReadOnlyFieldName, LValue);
        LValue := ReadFormFieldValue(LForm, LAnnot, LRequired);
        Check('Field 1 value (UTF-16, umlauts, surrogate pair)', LValue = CReadOnlyFieldValue,
          Format('%d code units', [Length(LValue)]));
        Check('Field 1 value buffer size', LRequired = FPDF_DWORD((Length(CReadOnlyFieldValue) + 1) * 2),
          UIntToStr(LRequired));
      finally
        FPDFPage_CloseAnnot(LAnnot);
      end;

      // Editing: focus, select all, replace
      LBefore := GContext.InvalidateCount;
      LAnnot := FPDFPage_GetAnnot(LPage, CEditableFieldIndex);
      try
        Check('FORM_SetFocusedAnnot', FPDF_BoolToBoolean(FORM_SetFocusedAnnot(LForm, LAnnot)));
      finally
        FPDFPage_CloseAnnot(LAnnot);
      end;
      Check('FORM_SelectAllText', FPDF_BoolToBoolean(FORM_SelectAllText(LForm, LPage)));
      FORM_ReplaceSelection(LForm, LPage, FPDF_WIDESTRING(PWideChar(CEditedFieldValue)));
      Info('FORM_ReplaceSelection returned');

      // Callback values: these cross the C to Delphi boundary
      Check('Invalidate called', GContext.InvalidateCount > LBefore,
        Format('%d calls', [GContext.InvalidateCount - LBefore]));
      Check('Invalidate page pointer', GContext.LastInvalidatePage = LPage);
      LLow := Min(GContext.LastInvalidateTop, GContext.LastInvalidateBottom);
      LHigh := Max(GContext.LastInvalidateTop, GContext.LastInvalidateBottom);
      Info(Format('Invalidate rect: left %g, top %g, right %g, bottom %g',
        [GContext.LastInvalidateLeft, GContext.LastInvalidateTop,
        GContext.LastInvalidateRight, GContext.LastInvalidateBottom]));
      Check('Invalidate rect (Double args) on the page and on the widget',
        (GContext.LastInvalidateLeft >= 0) and (GContext.LastInvalidateRight <= CFormPageWidth) and
        (GContext.LastInvalidateLeft < GContext.LastInvalidateRight) and
        (LLow >= 0) and (LHigh <= CFormPageHeight) and (LLow < LHigh) and
        (LLow <= 170) and (LHigh >= 140));
      Info(Format('SetTimer calls %d, last elapse %d ms, KillTimer calls %d',
        [GContext.SetTimerCount, GContext.LastTimerElapse, GContext.KillTimerCount]));
      if GContext.SetTimerCount > 0 then
        Check('SetTimer elapse (Integer arg) plausible',
          (GContext.LastTimerElapse > 0) and (GContext.LastTimerElapse < 60000),
          IntToStr(GContext.LastTimerElapse));

      Check('FORM_ForceToKillFocus', FPDF_BoolToBoolean(FORM_ForceToKillFocus(LForm)));
      LAnnot := FPDFPage_GetAnnot(LPage, CEditableFieldIndex);
      try
        LValue := ReadFormFieldValue(LForm, LAnnot);
        if LValue <> CEditedFieldValue then
        begin
          Info('actual after edit: ' + HexOf(LValue));
          Info('expected after edit: ' + HexOf(CEditedFieldValue));
        end;
        Check('Field 0 value after edit', LValue = CEditedFieldValue,
          Format('%d code units', [Length(LValue)]));
      finally
        FPDFPage_CloseAnnot(LAnnot);
      end;

      // Drawing
      LBitmap := FPDFBitmap_Create(CFormPageWidth, CFormPageHeight, 0);
      if Check('FPDFBitmap_Create', LBitmap <> nil) then
      try
        FPDFBitmap_FillRect(LBitmap, 0, 0, CFormPageWidth, CFormPageHeight, $FFFFFFFF);
        FPDF_RenderPageBitmap(LBitmap, LPage, 0, 0, CFormPageWidth, CFormPageHeight, 0, 0);
        LBefore := CountNonWhitePixels(LBitmap);
        FPDF_FFLDraw(LForm, LBitmap, LPage, 0, 0, CFormPageWidth, CFormPageHeight, 0, 0);
        LAfter := CountNonWhitePixels(LBitmap);
        Check('FPDF_FFLDraw paints the widgets', (LBefore = 0) and (LAfter > 2 * 250 * 25),
          Format('%d before, %d after', [LBefore, LAfter]));
      finally
        FPDFBitmap_Destroy(LBitmap);
      end;
    finally
      if LPage <> nil then
      begin
        if LForm <> nil then
          FORM_OnBeforeClosePage(LPage, LForm);
        FPDF_ClosePage(LPage);
      end;
      if LForm <> nil then
      begin
        FPDFDOC_ExitFormFillEnvironment(LForm);
        Check('Release called once on exit', GContext.ReleaseCount = 1,
          IntToStr(GContext.ReleaseCount));
        Check('Release got the info pointer', GContext.ReleaseInfo = @GContext.Info);
      end;
      if LDocument <> nil then
        FPDF_CloseDocument(LDocument);
    end;

    // Wrapper classes
    LPdfDocument := TPdfDocument.Create;
    try
      LPdfDocument.LoadFromStream(TBytesStream.Create(CreateAcroFormPdfBytes), True);
      Check('Wrapper: FormType = pftAcroForm', LPdfDocument.FormType = pftAcroForm);
      Check('Wrapper: FormFieldCount', LPdfDocument.Pages[0].FormFieldCount = CFormFieldCount,
        IntToStr(LPdfDocument.Pages[0].FormFieldCount));
      LField := LPdfDocument.Pages[0].FindFormField(CReadOnlyFieldName);
      if Check('Wrapper: FindFormField', LField <> nil) then
      begin
        Check('Wrapper: read-only field', LField.IsReadOnly);
        LValue := LField.Value;
        Check('Wrapper: read UTF-16 value', LValue = CReadOnlyFieldValue, HexOf(LValue));
      end;
      LField := LPdfDocument.Pages[0].FormFields[CEditableFieldIndex];
      Check('Wrapper: field type', LField.FieldType = fftTextField);
      Check('Wrapper: field rect', SameValue(LField.Rect.Top, 170, 0.01) and
        SameValue(LField.Rect.Bottom, 140, 0.01));
      LField.Value := CEditedFieldValue;
      LValue := LField.Value;
      // On Apple platforms PDFium truncates non-BMP characters when writing
      Check('Wrapper: write UTF-16 value', LValue = CEditedFieldValue, HexOf(LValue));

      LBitmap := FPDFBitmap_Create(CFormPageWidth, CFormPageHeight, 0);
      if Check('Wrapper: FPDFBitmap_Create', LBitmap <> nil) then
      try
        FPDFBitmap_FillRect(LBitmap, 0, 0, CFormPageWidth, CFormPageHeight, $FFFFFFFF);
        LPdfDocument.Pages[0].DrawFormFields(LBitmap, 0, 0, CFormPageWidth, CFormPageHeight, 0, 0);
        LAfter := CountNonWhitePixels(LBitmap);
        Check('Wrapper: DrawFormFields paints the widgets', LAfter > 2 * 250 * 25,
          Format('%d pixels', [LAfter]));
      finally
        FPDFBitmap_Destroy(LBitmap);
      end;
      LPdfDocument.Close;
      Check('Wrapper: Close frees the form', not LPdfDocument.IsFormActive);

      // Check boxes, choice fields and saving
      LPdfDocument.LoadFromStream(TBytesStream.Create(CreateWidgetsPdfBytes), True);
      LField := LPdfDocument.Pages[0].FormFields[CCheckBoxIndex];
      LField.Checked := True;
      Check('Wrapper: check box can be checked', LField.Checked);
      LField := LPdfDocument.Pages[0].FormFields[CRadioAIndex];
      LField.Checked := True;
      Check('Wrapper: radio group switches', LField.Checked and
        not LPdfDocument.Pages[0].FormFields[CRadioBIndex].Checked);
      LField := LPdfDocument.Pages[0].FormFields[CComboIndex];
      Check('Wrapper: combo option label', LField.Options[2] = CComboThirdOption, HexOf(LField.Options[2]));
      LField.SelectedIndex := 2;
      Check('Wrapper: combo selection', LField.SelectedIndex = 2);
      LField := LPdfDocument.Pages[0].FormFields[CMultiListIndex];
      LField.SetOptionSelected(1, True);
      Check('Wrapper: multi select list', LField.IsOptionSelected(0) and LField.IsOptionSelected(1) and
        LField.IsOptionSelected(2));
      LSaved := TBytesStream.Create;
      try
        LPdfDocument.SaveToStream(LSaved);
        Check('Wrapper: SaveToStream writes data', LSaved.Size > 0, IntToStr(LSaved.Size));
        LPdfDocument.LoadFromStream(TBytesStream.Create(Copy(LSaved.Bytes, 0, LSaved.Size)), True);
        Check('Wrapper: saved values persist',
          LPdfDocument.Pages[0].FormFields[CCheckBoxIndex].Checked and
          LPdfDocument.Pages[0].FormFields[CRadioAIndex].Checked and
          (LPdfDocument.Pages[0].FormFields[CComboIndex].SelectedIndex = 2));
      finally
        LSaved.Free;
      end;
    finally
      LPdfDocument.Free;
    end;
  except
    on E: EProbeStop do
      ALog('STOP ' + E.Message);
    on E: Exception do
    begin
      Inc(LFailed);
      ALog('FAIL exception ' + E.ClassName + ': ' + E.Message);
    end;
  end;
  TPdfLibrary.Finalize;

  Result := LFailed = 0;
  if Result then
    ALog(Format('PROBE RESULT: PASS (%d checks)', [LPassed]))
  else
    ALog(Format('PROBE RESULT: FAIL (%d passed, %d failed)', [LPassed, LFailed]));
end;

end.
