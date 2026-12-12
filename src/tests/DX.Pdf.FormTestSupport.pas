{*******************************************************************************
  Unit: DX.Pdf.FormTestSupport

  Part of DX Pdfium4D - Delphi Cross-Platform Wrapper für Pdfium
  https://github.com/omonien/DX-Pdfium4D

  Description:
    Shared helpers for the form filling tests and the on-device form probe:
    - builds a small AcroForm PDF in memory (one editable text field and
      one read-only text field with a non-ASCII value)
    - a form fill context that wraps FPDF_FORMFILLINFO and records every
      callback PDFium makes (Release, Invalidate, SetTimer, KillTimer)
    - two-step UTF-16 readers for field names and values

  Author: Olaf Monien
  Copyright (c) 2026 Olaf Monien
  License: MIT - see LICENSE file
*******************************************************************************}
unit DX.Pdf.FormTestSupport;

interface

uses
  System.SysUtils,
  DX.Pdf.API;

const
  // Page size of the generated form PDF in points
  CFormPageWidth = 300;
  CFormPageHeight = 200;

  CFormFieldCount = 2;
  CEditableFieldIndex = 0;
  CReadOnlyFieldIndex = 1;

  CEditableFieldName = 'Name';
  CEditableFieldValue = 'Hello';
  CReadOnlyFieldName = 'Locked';
  // "Grüße " followed by U+1F600 (grinning face) as a UTF-16 surrogate pair.
  // Written with code points so the source stays plain ASCII.
  CReadOnlyFieldValue = 'Gr'#$00FC#$00DF'e '#$D83D#$DE00;
  // Value typed into the editable field by the editing tests:
  // "Neu äöü " followed by U+1F680 (rocket).
  CEditedFieldValue = 'Neu '#$00E4#$00F6#$00FC' '#$D83D#$DE80;

  // Layout of CreateWidgetsPdfBytes: widget (annotation) indexes on page 0
  CWidgetsFieldCount = 8;
  CCheckBoxIndex = 0;         // "Agree", unchecked
  CFixedCheckBoxIndex = 1;    // "Fixed", checked and read-only
  CRadioAIndex = 2;           // group "Color", not selected
  CRadioBIndex = 3;           // group "Color", selected
  CComboIndex = 4;            // "Fruit", options Apple, Banana, Kaese (with umlaut), Banana selected
  CEditComboIndex = 5;        // "Free", combo box that allows typing, value "Custom"
  CListIndex = 6;             // "Size", options S, M, L, M selected
  CMultiListIndex = 7;        // "Tags", multi select, labels One, Two, Three, One and Three selected

  CCheckBoxName = 'Agree';
  CFixedCheckBoxName = 'Fixed';
  CRadioGroupName = 'Color';
  CComboName = 'Fruit';
  CEditComboName = 'Free';
  CListName = 'Size';
  CMultiListName = 'Tags';
  // Third option of the "Fruit" combo box: "Käse"
  CComboThirdOption = 'K'#$00E4'se';

type
  // PDFium hands the FPDF_FORMFILLINFO pointer back to every callback.
  // Info must stay the first field, so that pointer is also a pointer to
  // the whole context. The record must not move while the form handle is
  // alive (keep it in a class field or a global, never in a local that
  // goes out of scope before FPDFDOC_ExitFormFillEnvironment returns).
  PPdfFormContext = ^TPdfFormContext;
  TPdfFormContext = record
    Info: FPDF_FORMFILLINFO;
    ReleaseCount: Integer;
    ReleaseInfo: PFPDF_FORMFILLINFO;
    InvalidateCount: Integer;
    LastInvalidatePage: FPDF_PAGE;
    LastInvalidateLeft: Double;
    LastInvalidateTop: Double;
    LastInvalidateRight: Double;
    LastInvalidateBottom: Double;
    SetTimerCount: Integer;
    LastTimerElapse: Integer;
    KillTimerCount: Integer;
    NextTimerId: Integer;
  end;

/// <summary>
///   Zeroes the context, sets Version 1 and installs the recording
///   callbacks. JavaScriptPlatform stays nil.
/// </summary>
procedure InitFormContext(var AContext: TPdfFormContext; AVersion: Integer = 1);

/// <summary>
///   Minimal AcroForm PDF: one page, two text fields (see the constants above).
/// </summary>
function CreateAcroFormPdfBytes: TBytes;

/// <summary>
///   One page with check boxes, a radio group, combo boxes and list boxes
///   (see the widget index constants above).
/// </summary>
function CreateWidgetsPdfBytes: TBytes;

/// <summary>
///   Same page layout without an AcroForm dictionary and without annotations.
/// </summary>
function CreateNoFormPdfBytes: TBytes;

/// <summary>
///   Reads a field name with the two-step protocol (ask for the size first,
///   then fill the buffer). Returns the size PDFium reported in ARequiredBytes.
/// </summary>
function ReadFormFieldName(AForm: FPDF_FORMHANDLE; AAnnotation: FPDF_ANNOTATION;
  out ARequiredBytes: FPDF_DWORD): string; overload;
function ReadFormFieldName(AForm: FPDF_FORMHANDLE; AAnnotation: FPDF_ANNOTATION): string; overload;

/// <summary>
///   Reads a field value with the two-step protocol.
/// </summary>
function ReadFormFieldValue(AForm: FPDF_FORMHANDLE; AAnnotation: FPDF_ANNOTATION;
  out ARequiredBytes: FPDF_DWORD): string; overload;
function ReadFormFieldValue(AForm: FPDF_FORMHANDLE; AAnnotation: FPDF_ANNOTATION): string; overload;

/// <summary>
///   Counts pixels of a 32 bpp bitmap that are not pure white.
/// </summary>
function CountNonWhitePixels(ABitmap: FPDF_BITMAP): Integer;

implementation

{ Callbacks }

procedure FormRelease(AInfo: PFPDF_FORMFILLINFO); cdecl;
var
  LContext: PPdfFormContext;
begin
  LContext := PPdfFormContext(AInfo);
  Inc(LContext^.ReleaseCount);
  LContext^.ReleaseInfo := AInfo;
end;

procedure FormInvalidate(AInfo: PFPDF_FORMFILLINFO; APage: FPDF_PAGE;
  ALeft, ATop, ARight, ABottom: Double); cdecl;
var
  LContext: PPdfFormContext;
begin
  LContext := PPdfFormContext(AInfo);
  Inc(LContext^.InvalidateCount);
  LContext^.LastInvalidatePage := APage;
  LContext^.LastInvalidateLeft := ALeft;
  LContext^.LastInvalidateTop := ATop;
  LContext^.LastInvalidateRight := ARight;
  LContext^.LastInvalidateBottom := ABottom;
end;

function FormSetTimer(AInfo: PFPDF_FORMFILLINFO; AElapse: Integer;
  ACallback: TFPDFFormTimerCallback): Integer; cdecl;
var
  LContext: PPdfFormContext;
begin
  // The timer is only recorded, never fired. PDFium uses it for the caret
  // blink, which the tests do not need.
  LContext := PPdfFormContext(AInfo);
  Inc(LContext^.SetTimerCount);
  LContext^.LastTimerElapse := AElapse;
  Inc(LContext^.NextTimerId);
  Result := LContext^.NextTimerId;
end;

procedure FormKillTimer(AInfo: PFPDF_FORMFILLINFO; ATimerId: Integer); cdecl;
begin
  Inc(PPdfFormContext(AInfo)^.KillTimerCount);
end;

procedure InitFormContext(var AContext: TPdfFormContext; AVersion: Integer);
begin
  // PDFium reads every field of the version 1 layout, including
  // JavaScriptPlatform, so the whole record has to start zeroed.
  FillChar(AContext, SizeOf(AContext), 0);
  AContext.Info.Version := AVersion;
  AContext.Info.Release := FormRelease;
  AContext.Info.Invalidate := FormInvalidate;
  AContext.Info.SetTimer := FormSetTimer;
  AContext.Info.KillTimer := FormKillTimer;
end;

{ PDF generation }

function Utf16BEHexString(const AText: string): RawByteString;
var
  LChar: Char;
begin
  // PDF text strings in UTF-16BE start with the byte order mark FE FF.
  // Delphi strings are UTF-16 already, so every Char is one code unit.
  Result := '<FEFF';
  for LChar in AText do
    Result := Result + RawByteString(IntToHex(Ord(LChar), 4));
  Result := Result + '>';
end;

function AppearanceStream(const AColor: RawByteString): RawByteString;
var
  LContent: RawByteString;
begin
  // Solid rectangle over the whole widget, so drawing it is easy to detect
  LContent := AColor + ' rg 0 0 260 30 re f';
  Result := '<< /Type /XObject /Subtype /Form /BBox [0 0 260 30] /Length ' +
    RawByteString(IntToStr(Length(LContent))) + ' >>'#10'stream'#10 + LContent +
    #10'endstream';
end;

function BuildPdf(const AObjects: array of RawByteString): TBytes;
var
  LPdf: RawByteString;
  LOffsets: array of Integer;
  LXref: Integer;
  I: Integer;
begin
  // Writes the objects with a correct cross reference table, so PDFium
  // does not need to repair the file.
  LPdf := '%PDF-1.7'#10;
  SetLength(LOffsets, Length(AObjects));
  for I := 0 to High(AObjects) do
  begin
    LOffsets[I] := Length(LPdf);
    LPdf := LPdf + RawByteString(IntToStr(I + 1)) + ' 0 obj'#10 + AObjects[I] +
      #10'endobj'#10;
  end;
  LXref := Length(LPdf);
  LPdf := LPdf + 'xref'#10'0 ' + RawByteString(IntToStr(Length(AObjects) + 1)) + #10 +
    '0000000000 65535 f '#10;
  for I := 0 to High(LOffsets) do
    LPdf := LPdf + RawByteString(Format('%.10d', [LOffsets[I]])) + ' 00000 n '#10;
  LPdf := LPdf + 'trailer'#10'<< /Size ' + RawByteString(IntToStr(Length(AObjects) + 1)) +
    ' /Root 1 0 R >>'#10'startxref'#10 + RawByteString(IntToStr(LXref)) + #10'%%EOF'#10;

  SetLength(Result, Length(LPdf));
  Move(PAnsiChar(LPdf)^, Result[0], Length(LPdf));
end;

function CreateAcroFormPdfBytes: TBytes;
begin
  Result := BuildPdf([
    // 1: catalog with the AcroForm
    '<< /Type /Catalog /Pages 2 0 R /AcroForm 5 0 R >>',
    // 2: page tree
    '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
    // 3: the page with both widgets
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 300 200] /Contents 4 0 R ' +
      '/Resources << /Font << /Helv 8 0 R >> >> /Annots [6 0 R 7 0 R] >>',
    // 4: empty page content, so every non-white pixel comes from a widget
    '<< /Length 0 >>'#10'stream'#10#10'endstream',
    // 5: AcroForm dictionary
    '<< /Fields [6 0 R 7 0 R] /DA (/Helv 12 Tf 0 g) /DR << /Font << /Helv 8 0 R >> >> >>',
    // 6: editable text field (field and widget in one dictionary)
    '<< /Type /Annot /Subtype /Widget /FT /Tx /T (' + CEditableFieldName + ') /V (' +
      CEditableFieldValue + ') /DA (/Helv 12 Tf 0 g) /Rect [20 140 280 170] /F 4 /P 3 0 R ' +
      '/MK << /BG [0.8 0.9 1] >> /AP << /N 9 0 R >> >>',
    // 7: read-only text field (Ff bit 1) with a UTF-16BE value
    '<< /Type /Annot /Subtype /Widget /FT /Tx /T (' + CReadOnlyFieldName + ') /V ' +
      Utf16BEHexString(CReadOnlyFieldValue) + ' /Ff 1 /DA (/Helv 12 Tf 0 g) ' +
      '/Rect [20 60 280 90] /F 4 /P 3 0 R /MK << /BG [1 0.9 0.8] >> /AP << /N 10 0 R >> >>',
    // 8: font for the default appearance
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>',
    // 9, 10: normal appearance streams of the two widgets
    AppearanceStream('0.2 0.4 0.8'),
    AppearanceStream('0.8 0.4 0.2')
  ]);
end;

function ButtonAppearance(const AGray: RawByteString): RawByteString;
var
  LContent: RawByteString;
begin
  LContent := AGray + ' g 0 0 20 20 re f';
  Result := '<< /Type /XObject /Subtype /Form /BBox [0 0 20 20] /Length ' +
    RawByteString(IntToStr(Length(LContent))) + ' >>'#10'stream'#10 + LContent +
    #10'endstream';
end;

function CreateWidgetsPdfBytes: TBytes;
const
  CFruitOptions = '/Opt [(Apple) (Banana) ';
begin
  Result := BuildPdf([
    // 1: catalog
    '<< /Type /Catalog /Pages 2 0 R /AcroForm 5 0 R >>',
    // 2: page tree
    '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
    // 3: page, widgets in the order of the index constants
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 300 200] /Contents 4 0 R ' +
      '/Resources << /Font << /Helv 15 0 R >> >> /Annots [6 0 R 7 0 R 8 0 R 9 0 R 10 0 R 11 0 R 12 0 R 13 0 R] >>',
    // 4: empty content
    '<< /Length 0 >>'#10'stream'#10#10'endstream',
    // 5: AcroForm; the radio group is the parent object 14
    '<< /Fields [6 0 R 7 0 R 14 0 R 10 0 R 11 0 R 12 0 R 13 0 R] /DA (/Helv 12 Tf 0 g) ' +
      '/DR << /Font << /Helv 15 0 R >> >> >>',
    // 6: check box, unchecked
    '<< /Type /Annot /Subtype /Widget /FT /Btn /T (' + CCheckBoxName + ') /V /Off /AS /Off ' +
      '/Rect [20 160 40 180] /F 4 /P 3 0 R /AP << /N << /Yes 16 0 R /Off 17 0 R >> >> >>',
    // 7: read-only check box, checked
    '<< /Type /Annot /Subtype /Widget /FT /Btn /Ff 1 /T (' + CFixedCheckBoxName + ') /V /Yes /AS /Yes ' +
      '/Rect [60 160 80 180] /F 4 /P 3 0 R /AP << /N << /Yes 16 0 R /Off 17 0 R >> >> >>',
    // 8, 9: radio buttons A and B of the group
    '<< /Type /Annot /Subtype /Widget /Parent 14 0 R /AS /Off /Rect [20 120 40 140] /F 4 /P 3 0 R ' +
      '/AP << /N << /A 16 0 R /Off 17 0 R >> >> >>',
    '<< /Type /Annot /Subtype /Widget /Parent 14 0 R /AS /B /Rect [60 120 80 140] /F 4 /P 3 0 R ' +
      '/AP << /N << /B 16 0 R /Off 17 0 R >> >> >>',
    // 10: combo box
    '<< /Type /Annot /Subtype /Widget /FT /Ch /Ff 131072 /T (' + CComboName + ') ' + CFruitOptions +
      Utf16BEHexString(CComboThirdOption) + '] /V (Banana) /DA (/Helv 12 Tf 0 g) ' +
      '/Rect [20 80 140 100] /F 4 /P 3 0 R /MK << /BG [1 1 0.8] >> >>',
    // 11: combo box that allows typing (combo + edit)
    '<< /Type /Annot /Subtype /Widget /FT /Ch /Ff 393216 /T (' + CEditComboName + ') ' + CFruitOptions +
      Utf16BEHexString(CComboThirdOption) + '] /V (Custom) /DA (/Helv 12 Tf 0 g) ' +
      '/Rect [160 80 280 100] /F 4 /P 3 0 R /MK << /BG [1 1 0.8] >> >>',
    // 12: list box
    '<< /Type /Annot /Subtype /Widget /FT /Ch /T (' + CListName + ') /Opt [(S) (M) (L)] /V (M) /I [1] ' +
      '/DA (/Helv 12 Tf 0 g) /Rect [20 10 140 70] /F 4 /P 3 0 R /MK << /BG [0.9 1 0.9] >> >>',
    // 13: multi select list box with export value and label per option
    '<< /Type /Annot /Subtype /Widget /FT /Ch /Ff 2097152 /T (' + CMultiListName + ') ' +
      '/Opt [[(1) (One)] [(2) (Two)] [(3) (Three)]] /V [(1) (3)] /I [0 2] ' +
      '/DA (/Helv 12 Tf 0 g) /Rect [160 10 280 70] /F 4 /P 3 0 R /MK << /BG [0.9 1 0.9] >> >>',
    // 14: radio group (radio + no toggle to off)
    '<< /FT /Btn /Ff 49152 /T (' + CRadioGroupName + ') /V /B /Kids [8 0 R 9 0 R] >>',
    // 15: font
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>',
    // 16, 17: on and off appearance of the buttons
    ButtonAppearance('0.2'),
    ButtonAppearance('0.9')
  ]);
end;

function CreateNoFormPdfBytes: TBytes;
begin
  Result := BuildPdf([
    '<< /Type /Catalog /Pages 2 0 R >>',
    '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 300 200] /Contents 4 0 R /Resources << >> >>',
    '<< /Length 0 >>'#10'stream'#10#10'endstream'
  ]);
end;

{ Field readers }

type
  TFieldTextReader = function(AForm: FPDF_FORMHANDLE; AAnnotation: FPDF_ANNOTATION;
    ABuffer: PWideChar; ABufferBytes: FPDF_DWORD): FPDF_DWORD; cdecl;

function ReadFieldText(AReader: TFieldTextReader; AForm: FPDF_FORMHANDLE;
  AAnnotation: FPDF_ANNOTATION; out ARequiredBytes: FPDF_DWORD): string;
var
  LBuffer: TArray<WideChar>;
  LChars: Integer;
begin
  Result := '';
  // Step 1: ask for the size in bytes, including the UTF-16 terminator
  ARequiredBytes := AReader(AForm, AAnnotation, nil, 0);
  if ARequiredBytes < SizeOf(WideChar) then
    Exit;
  // Step 2: fill a buffer of exactly that size
  LChars := Integer(ARequiredBytes div SizeOf(WideChar));
  SetLength(LBuffer, LChars);
  if AReader(AForm, AAnnotation, @LBuffer[0], ARequiredBytes) <> ARequiredBytes then
    Exit;
  SetString(Result, PWideChar(@LBuffer[0]), LChars - 1);
end;

function ReadFormFieldName(AForm: FPDF_FORMHANDLE; AAnnotation: FPDF_ANNOTATION;
  out ARequiredBytes: FPDF_DWORD): string;
begin
  Result := ReadFieldText(FPDFAnnot_GetFormFieldName, AForm, AAnnotation, ARequiredBytes);
end;

function ReadFormFieldName(AForm: FPDF_FORMHANDLE; AAnnotation: FPDF_ANNOTATION): string;
var
  LBytes: FPDF_DWORD;
begin
  Result := ReadFormFieldName(AForm, AAnnotation, LBytes);
end;

function ReadFormFieldValue(AForm: FPDF_FORMHANDLE; AAnnotation: FPDF_ANNOTATION;
  out ARequiredBytes: FPDF_DWORD): string;
begin
  Result := ReadFieldText(FPDFAnnot_GetFormFieldValue, AForm, AAnnotation, ARequiredBytes);
end;

function ReadFormFieldValue(AForm: FPDF_FORMHANDLE; AAnnotation: FPDF_ANNOTATION): string;
var
  LBytes: FPDF_DWORD;
begin
  Result := ReadFormFieldValue(AForm, AAnnotation, LBytes);
end;

{ Bitmaps }

function CountNonWhitePixels(ABitmap: FPDF_BITMAP): Integer;
var
  LWidth, LHeight, LStride, X, Y: Integer;
  LRow: PCardinal;
begin
  Result := 0;
  LWidth := FPDFBitmap_GetWidth(ABitmap);
  LHeight := FPDFBitmap_GetHeight(ABitmap);
  LStride := FPDFBitmap_GetStride(ABitmap);
  for Y := 0 to LHeight - 1 do
  begin
    LRow := PCardinal(PByte(FPDFBitmap_GetBuffer(ABitmap)) + Y * LStride);
    for X := 0 to LWidth - 1 do
    begin
      // BGRx: ignore the unused fourth byte
      if (LRow^ and $00FFFFFF) <> $00FFFFFF then
        Inc(Result);
      Inc(LRow);
    end;
  end;
end;

end.
