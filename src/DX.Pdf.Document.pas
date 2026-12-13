{*******************************************************************************
  Unit: DX.Pdf.Document

  Part of DX Pdfium4D - Delphi Cross-Platform Wrapper für Pdfium
  https://github.com/omonien/DX-Pdfium4D

  Description:
    Object-oriented wrapper for PDFium library.
    Provides high-level access to PDF documents with automatic resource management.
    All classes use reference counting and automatic cleanup.

  Author: Olaf Monien
  Copyright (c) 2025 Olaf Monien
  License: MIT - see LICENSE file
*******************************************************************************}
unit DX.Pdf.Document;

interface

uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.Generics.Collections,
  System.UITypes,
  DX.Pdf.API;

type
  EPdfException = class(Exception);
  EPdfLoadException = class(EPdfException);
  EPdfPageException = class(EPdfException);
  EPdfRenderException = class(EPdfException);
  EPdfFormException = class(EPdfException);
  EPdfSaveException = class(EPdfException);

  TPdfPage = class;
  TPdfDocument = class;
  TPdfStreamAdapter = class;
  TPdfForm = class;
  TPdfFormField = class;

  /// <summary>
  /// Form technology used by a document (FPDF_GetFormType)
  /// </summary>
  TPdfFormType = (pftNone, pftAcroForm, pftXfaFull, pftXfaForeground);

  /// <summary>
  /// Type of an interactive form field (FPDF_FORMFIELD_*)
  /// </summary>
  TPdfFormFieldType = (fftUnknown, fftPushButton, fftCheckBox, fftRadioButton,
    fftComboBox, fftListBox, fftTextField, fftSignature);

  /// <summary>
  /// How TPdfDocument.SaveToFile and SaveToStream write the document
  /// (flags of FPDF_SaveAsCopy)
  /// </summary>
  /// <remarks>
  /// psmFullRewrite writes a complete new file. psmIncremental appends the
  /// changes to the original bytes, which keeps signatures of the original
  /// valid. psmRemoveSecurity writes a full copy without encryption.
  /// </remarks>
  TPdfSaveMode = (psmFullRewrite, psmIncremental, psmRemoveSecurity);

  /// <summary>
  /// Called when PDFium wants a part of a page repainted, for example after
  /// a field value changed. ARect is in PDF page coordinates (origin
  /// bottom-left, Y up) and normalized: Top holds the larger Y. APage is nil
  /// when the page is not known to the form.
  /// </summary>
  TPdfFormInvalidateEvent = procedure(ASender: TObject; APage: TPdfPage;
    const ARect: TRectF) of object;

  /// <summary>
  /// Adapter class that bridges TStream to PDFium's FPDF_FILEACCESS interface
  /// Enables true streaming support without loading entire PDF into memory
  /// </summary>
  TPdfStreamAdapter = class
  private
    FStream: TStream;
    FFileAccess: FPDF_FILEACCESS;
    FOwnsStream: Boolean;
    class function GetBlockCallback(param: Pointer; position: FPDF_DWORD;
      pBuf: PByte; size: FPDF_DWORD): Integer; cdecl; static;
  public
    constructor Create(AStream: TStream; AOwnsStream: Boolean = False);
    destructor Destroy; override;

    property FileAccess: FPDF_FILEACCESS read FFileAccess;
    property Stream: TStream read FStream;
  end;

  IPageSearch = interface
    ['{1B27E43D-FEA8-4A5F-8615-BF4FFC79497E}']
    function FindNext: Boolean;
    function FindPrev: Boolean;
    function GetResultIndex: Integer;
    function GetCount: Integer;
  end;

  TSearchNotify = TProc;

  TPageSearch = class(TInterfacedObject, IPageSearch)
  private
    FHandleSearch: FPDF_SCHHANDLE;
    FPage: TPdfPage;
    FNotify: TSearchNotify;
    procedure NotifyHandle;
  public
    function FindNext: Boolean;
    function FindPrev: Boolean;
    function GetResultIndex: Integer;
    function GetCount: Integer;
    constructor Create(APage: TPdfPage; const AFindwhat: string; const AFlags: FPDF_DWORD; const AStartIndex: Integer); reintroduce;
    destructor Destroy; override;
  end;

  /// <summary>
  /// Represents a single page in a PDF document
  /// </summary>
  TPdfPage = class
  private
    FDocument: TPdfDocument;
    FHandle: FPDF_PAGE;
    FHandleText: FPDF_TEXTPAGE;
    FPageIndex: Integer;
    FWidth: Double;
    FHeight: Double;
    FSearchNotifies: TList<TSearchNotify>;
    // Set while the page is registered with the document's form
    // environment (FORM_OnAfterLoadPage was called)
    FForm: TPdfForm;
    FFormFields: TObjectList<TPdfFormField>;
    function GetRotation: Integer;
    procedure AddSearchNotify(ASearch: TSearchNotify);
    procedure RemoveSearchNotify(ASearch: TSearchNotify);
    procedure LoadFormFields;
    procedure FreeFormFields;
    function GetFormFieldCount: Integer;
    function GetFormField(AIndex: Integer): TPdfFormField;
  public
    constructor Create(ADocument: TPdfDocument; APageIndex: Integer);
    destructor Destroy; override;

    /// <summary>
    /// Page index (0-based)
    /// </summary>
    property PageIndex: Integer read FPageIndex;

    /// <summary>
    /// Page width in points (1/72 inch)
    /// </summary>
    property Width: Double read FWidth;

    /// <summary>
    /// Page height in points (1/72 inch)
    /// </summary>
    property Height: Double read FHeight;

    /// <summary>
    /// Page rotation (0, 90, 180, or 270 degrees)
    /// </summary>
    property Rotation: Integer read GetRotation;

    /// <summary>
    /// Internal PDFium page handle
    /// </summary>
    property Handle: FPDF_PAGE read FHandle;

    /// <summary>
    /// Internal PDFium text page handle
    /// </summary>
    property TextHandle: FPDF_TEXTPAGE read FHandleText;

    /// <summary>
    /// Returns the number of characters on this page
    /// </summary>
    function GetCharCount: Integer;

    /// <summary>
    /// Extracts text from the page
    /// </summary>
    function GetText(AStartIndex: Integer; ACount: Integer): string;

    function GetCharBox(const AIndex: Integer): TRectF;
    function GetCharIndexAtPos(const AX, AY, AXTolerance, AYTolerance: Double): Integer;

    /// <summary>
    /// Character index at a PDF-space point (origin bottom-left, Y up).
    /// Uses FPDFText_GetCharIndexAtPos with the given tolerance in page
    /// units. When that misses, returns the character whose box center is
    /// nearest, limited to AMaxDistance page units. A negative
    /// AMaxDistance removes the limit. Returns -1 when nothing qualifies.
    /// </summary>
    function CharIndexNearPos(const AX, AY, AXTolerance, AYTolerance: Double;
      const AMaxDistance: Double = 36): Integer;

    /// <summary>
    /// Unicode code point of the character at AIndex, or 0 when the index
    /// is outside the page.
    /// </summary>
    function GetUnicode(const AIndex: Integer): Cardinal;

    function GetCharRect(const AIndex: Integer; var ARect: TRectF): Boolean;

    /// <summary>
    /// Rectangle produced by FPDFText_CountRects, in PDF page coordinates
    /// (origin bottom-left, Y up). ARectIndex is a rectangle index, not a
    /// character index. CountRects must be called first.
    /// </summary>
    function GetRect(const ARectIndex: Integer; out ARect: TRectF): Boolean;

    function FindStart(const AFindwhat: string; const AFlags: FPDF_DWORD; const AStartIndex: Integer): IPageSearch;

    function CountRects(const AStartIndex, ACount: Integer): Integer;
    function GetBoundedText(const ARect: TRectF; const ABuffer: string): Integer;

    /// <summary>
    /// Converts a device pixel to PDF page coordinates.
    /// AStartX, AStartY, ASizeX, ASizeY and ARotate must match the values
    /// used to render the page. Page Y grows upward.
    /// </summary>
    function DeviceToPage(AStartX, AStartY, ASizeX, ASizeY, ARotate, ADeviceX, ADeviceY: Integer;
      out APageX, APageY: Double): Boolean;

    /// <summary>
    /// Converts a PDF page point to device pixels.
    /// Parameters match DeviceToPage. Page Y grows upward.
    /// </summary>
    function PageToDevice(AStartX, AStartY, ASizeX, ASizeY, ARotate: Integer;
      APageX, APageY: Double; out ADeviceX, ADeviceY: Integer): Boolean;

    /// <summary>
    /// Returns the form field with the given fully qualified name, or nil.
    /// When several widgets share a name (radio groups), the first one is
    /// returned.
    /// </summary>
    function FindFormField(const AName: string): TPdfFormField;

    /// <summary>
    /// Draws the interactive form fields of this page into ABitmap
    /// (FPDF_FFLDraw). FPDF_RenderPageBitmap does not draw widgets, so the
    /// renderers call this right after it, with the same position, size,
    /// rotation and flags. Does nothing when the document has no form or
    /// TPdfDocument.RenderFormFields is False.
    /// </summary>
    procedure DrawFormFields(ABitmap: FPDF_BITMAP; AStartX, AStartY, ASizeX, ASizeY,
      ARotate, AFlags: Integer);

    /// <summary>
    /// Number of form fields (widget annotations) on this page. The first
    /// access creates the document's form environment.
    /// </summary>
    property FormFieldCount: Integer read GetFormFieldCount;

    /// <summary>
    /// Form fields of this page, one entry per widget. The page owns the
    /// instances - do NOT free them. They stay valid until the page or the
    /// document is closed.
    /// </summary>
    property FormFields[AIndex: Integer]: TPdfFormField read GetFormField;
  end;

  /// <summary>
  /// One interactive form field widget on a page. Created and owned by
  /// TPdfPage (see TPdfPage.FormFields).
  /// </summary>
  TPdfFormField = class
  private
    FPage: TPdfPage;
    FAnnotIndex: Integer;
    FHandle: FPDF_ANNOTATION;
    FFieldType: TPdfFormFieldType;
    function GetFormHandle: FPDF_FORMHANDLE;
    function BeginEdit: FPDF_FORMHANDLE;
    procedure EndEdit(AForm: FPDF_FORMHANDLE);
    procedure RequireWritable;
    procedure RequireChoiceField;
    function GetName: string;
    function GetValue: string;
    procedure SetValue(const AValue: string);
    function GetChecked: Boolean;
    procedure SetChecked(AValue: Boolean);
    function GetOptionCount: Integer;
    function GetOption(AIndex: Integer): string;
    function GetSelectedIndex: Integer;
    procedure SetSelectedIndex(AValue: Integer);
    function GetIsMultiSelect: Boolean;
    function GetFlags: Integer;
    function GetIsReadOnly: Boolean;
    function GetIsRequired: Boolean;
    function GetRect: TRectF;
  public
    constructor Create(APage: TPdfPage; AAnnotIndex: Integer; AHandle: FPDF_ANNOTATION;
      AFieldType: TPdfFormFieldType);
    destructor Destroy; override;

    /// <summary>
    /// Page the field belongs to
    /// </summary>
    property Page: TPdfPage read FPage;

    /// <summary>
    /// Index of the widget annotation on the page (FPDFPage_GetAnnot)
    /// </summary>
    property AnnotIndex: Integer read FAnnotIndex;

    /// <summary>
    /// Internal PDFium annotation handle
    /// </summary>
    property Handle: FPDF_ANNOTATION read FHandle;

    property FieldType: TPdfFormFieldType read FFieldType;

    /// <summary>
    /// Fully qualified field name, e.g. "address.street"
    /// </summary>
    property Name: string read GetName;

    /// <summary>
    /// Raw field flags (FPDF_FORMFLAG_* values)
    /// </summary>
    property Flags: Integer read GetFlags;

    property IsReadOnly: Boolean read GetIsReadOnly;
    property IsRequired: Boolean read GetIsRequired;

    /// <summary>
    /// Widget rectangle in PDF page coordinates (origin bottom-left, Y up).
    /// Top holds the larger Y, like TPdfPage.GetRect.
    /// </summary>
    property Rect: TRectF read GetRect;

    /// <summary>
    /// Field value as UTF-16 text. Writing is supported for text fields only
    /// and goes through PDFium's form filler (focus, select all, replace
    /// selection, kill focus), so PDFium applies the field rules such as
    /// MaxLen, regenerates the appearance and fires OnInvalidate and
    /// OnChange of TPdfDocument.Form. Raises EPdfFormException for read-only
    /// fields and for other field types.
    /// </summary>
    /// <remarks>
    /// PDFium limitation on Apple platforms (macOS, iOS): wchar_t is 32 bit
    /// there, and PDFium's edit control stores each inserted character as
    /// uint16_t. Characters outside the BMP (most emoji) are truncated when
    /// written, U+1F680 becomes U+F680. Reading such values works on all
    /// platforms.
    /// </remarks>
    property Value: string read GetValue write SetValue;

    /// <summary>
    /// State of a check box or radio button. Setting it clicks the widget
    /// through PDFium, so the field rules (export value, radio groups) apply.
    /// A radio button cannot be unchecked directly: check another button of
    /// the group instead. Raises EPdfFormException for other field types,
    /// read-only fields, and when PDFium does not change the state.
    /// </summary>
    property Checked: Boolean read GetChecked write SetChecked;

    /// <summary>
    /// Number of options of a combo box or list box. Raises
    /// EPdfFormException for other field types.
    /// </summary>
    property OptionCount: Integer read GetOptionCount;

    /// <summary>
    /// Label of an option (0-based) as shown to the user
    /// </summary>
    property Options[AIndex: Integer]: string read GetOption;

    /// <summary>
    /// True for a list box that allows more than one selected option
    /// </summary>
    property IsMultiSelect: Boolean read GetIsMultiSelect;

    /// <summary>
    /// Index of the first selected option, or -1. Setting it selects that
    /// option and deselects all others; -1 clears a list box (a combo box
    /// always keeps one option). Raises EPdfFormException for other field
    /// types and read-only fields.
    /// </summary>
    property SelectedIndex: Integer read GetSelectedIndex write SetSelectedIndex;

    function IsOptionSelected(AIndex: Integer): Boolean;

    /// <summary>
    /// Selects or deselects one option. In a list box without multi select,
    /// selecting replaces the previous selection.
    /// </summary>
    procedure SetOptionSelected(AIndex: Integer; ASelected: Boolean);
  end;

  /// <summary>
  /// Form fill environment of a document (FPDFDOC_InitFormFillEnvironment).
  /// Created on demand by TPdfDocument.Form and owned by the document. It
  /// registers the document's pages with PDFium (FORM_OnAfterLoadPage /
  /// FORM_OnBeforeClosePage) for as long as both exist.
  /// </summary>
  TPdfForm = class
  private type
    PFormFillInfo = ^TFormFillInfo;
    TFormFillInfo = record
      // Must stay the first field: PDFium passes a pointer to Info back to
      // every callback, which is then also a pointer to the whole record
      Info: FPDF_FORMFILLINFO;
      Form: TPdfForm;
    end;
  private
    FDocument: TPdfDocument;
    FHandle: FPDF_FORMHANDLE;
    // PDFium keeps a pointer to this record until
    // FPDFDOC_ExitFormFillEnvironment returns, so it lives in the object
    FFillInfo: TFormFillInfo;
    FPages: TList<TPdfPage>;
    FOnInvalidate: TPdfFormInvalidateEvent;
    FOnChange: TNotifyEvent;
    FInvalidateListeners: TList<TPdfFormInvalidateEvent>;
    procedure AttachPage(APage: TPdfPage);
    procedure DetachPage(APage: TPdfPage);
    function FindPage(AHandle: FPDF_PAGE): TPdfPage;
    class procedure InvalidateCallback(AInfo: PFPDF_FORMFILLINFO; APage: FPDF_PAGE;
      ALeft, ATop, ARight, ABottom: Double); cdecl; static;
    class procedure ChangeCallback(AInfo: PFPDF_FORMFILLINFO); cdecl; static;
  public
    /// <summary>
    /// Use TPdfDocument.Form instead of creating instances directly
    /// </summary>
    constructor Create(ADocument: TPdfDocument);
    destructor Destroy; override;

    /// <summary>
    /// Removes the focus from the focused field and commits its edit
    /// </summary>
    function KillFocus: Boolean;

    /// <summary>
    /// Registers an additional handler for invalidate notifications. Unlike
    /// OnInvalidate, which belongs to the application, listeners are meant
    /// for components such as the viewers, so they never replace a handler
    /// the application assigned. Listeners die with the form.
    /// </summary>
    procedure AddInvalidateListener(const AListener: TPdfFormInvalidateEvent);
    procedure RemoveInvalidateListener(const AListener: TPdfFormInvalidateEvent);

    property Document: TPdfDocument read FDocument;

    /// <summary>
    /// Internal PDFium form handle
    /// </summary>
    property Handle: FPDF_FORMHANDLE read FHandle;

    /// <summary>
    /// Fired when PDFium asks for a repaint of a page area
    /// </summary>
    property OnInvalidate: TPdfFormInvalidateEvent read FOnInvalidate write FOnInvalidate;

    /// <summary>
    /// Fired when the content of a form field changed
    /// </summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

  /// <summary>
  /// Represents a PDF document
  /// </summary>
  TPdfDocument = class
  private
    FHandle: FPDF_DOCUMENT;
    FPageCount: Integer;
    FFileName: string;
    FStreamAdapter: TPdfStreamAdapter; // Stream adapter must remain valid while document is open!
    FPages: TArray<TPdfPage>;
    FForm: TPdfForm;
    FRenderFormFields: Boolean;
    function GetPage(AIndex: Integer): TPdfPage;
    function GetForm: TPdfForm;
    function GetFormType: TPdfFormType;
  protected
    function SaveWithFlags(AStream: TStream; AMode: TPdfSaveMode;
      AFileVersion: Integer): Boolean; virtual;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>
    /// Loads a PDF document from a file
    /// </summary>
    procedure LoadFromFile(const AFileName: string; const APassword: string = '');

    /// <summary>
    /// Loads a PDF document from a stream with efficient streaming support
    /// </summary>
    /// <remarks>
    /// This method uses PDFium's custom file access API for efficient streaming.
    /// The stream is NOT loaded entirely into memory - PDFium reads blocks on demand.
    /// The stream must remain valid and seekable for the lifetime of the document.
    /// Ideal for large PDFs, network streams, or memory-constrained scenarios.
    /// </remarks>
    /// <param name="AStream">Source stream (must support seeking)</param>
    /// <param name="AOwnsStream">If true, the document takes ownership and will free the stream on Close</param>
    /// <param name="APassword">Optional password for encrypted PDFs</param>
    procedure LoadFromStream(AStream: TStream; AOwnsStream: Boolean = False; const APassword: string = '');

    /// <summary>
    /// Writes the document, including changed form field values, to a
    /// stream. A pending edit in the form is committed first.
    /// </summary>
    /// <param name="AMode">Full rewrite (default), incremental or without security</param>
    /// <param name="AFileVersion">PDF version times ten (17 for 1.7); 0 keeps the version of the document</param>
    procedure SaveToStream(AStream: TStream; AMode: TPdfSaveMode = psmFullRewrite;
      AFileVersion: Integer = 0);

    /// <summary>
    /// Writes the document to a file, see SaveToStream. The target must not
    /// be the file the document was loaded from, because PDFium keeps that
    /// file open; raises EPdfSaveException in that case. The target is
    /// replaced only after a complete save to a sibling temporary file.
    /// </summary>
    procedure SaveToFile(const AFileName: string; AMode: TPdfSaveMode = psmFullRewrite;
      AFileVersion: Integer = 0);

    /// <summary>
    /// Closes the currently loaded document
    /// </summary>
    procedure Close;

    /// <summary>
    /// Checks if a document is currently loaded
    /// </summary>
    function IsLoaded: Boolean;

    /// <summary>
    /// Gets a page by index (0-based). Caller is responsible for freeing the page.
    /// </summary>
    function GetPageByIndex(AIndex: Integer): TPdfPage;

    /// <summary>
    /// Gets the PDF file version (e.g., 14 for PDF 1.4, 17 for PDF 1.7)
    /// </summary>
    function GetFileVersion: Integer;

    /// <summary>
    /// Gets the PDF version as a string (e.g., "1.4", "1.7")
    /// </summary>
    function GetFileVersionString: string;

    /// <summary>
    /// Gets metadata from the PDF document (Title, Author, Subject, Keywords, Creator, Producer, CreationDate, ModDate)
    /// </summary>
    function GetMetadata(const ATag: string): string;

    /// <summary>
    /// Checks if the document is PDF/A compliant and returns the version (e.g., "PDF/A-1b", "PDF/A-2u")
    /// </summary>
    function GetPdfAInfo: string;

    /// <summary>
    /// True when the document contains an interactive form
    /// </summary>
    function HasForm: Boolean;

    /// <summary>
    /// True when the form environment exists (TPdfDocument.Form was used)
    /// </summary>
    function IsFormActive: Boolean;

    /// <summary>
    /// Form technology of the document; pftNone when no document is loaded
    /// </summary>
    property FormType: TPdfFormType read GetFormType;

    /// <summary>
    /// Form fill environment, created on first access and freed by Close.
    /// The document owns it - do NOT free it manually.
    /// </summary>
    property Form: TPdfForm read GetForm;

    /// <summary>
    /// When True (default), rendering a page of a document with a form also
    /// draws its form fields. This creates the form environment on demand.
    /// </summary>
    property RenderFormFields: Boolean read FRenderFormFields write FRenderFormFields;

    /// <summary>
    /// Number of pages in the document
    /// </summary>
    property PageCount: Integer read FPageCount;

    /// <summary>
    /// File name of the loaded document
    /// </summary>
    property FileName: string read FFileName;

    /// <summary>
    /// Internal PDFium document handle
    /// </summary>
    property Handle: FPDF_DOCUMENT read FHandle;

    /// <summary>
    /// Provides cached, indexed access to the document pages.
    /// Pages are created on first access and managed by the document.
    /// The document owns the page instances - do NOT free them manually.
    /// </summary>
    property Pages[AIndex: Integer]: TPdfPage read GetPage; default;
  end;

  /// <summary>
  /// Global PDFium library manager (singleton)
  /// </summary>
  TPdfLibrary = class
  private
    class var FInstance: TPdfLibrary;
    class var FInitialized: Boolean;
    class var FReferenceCount: Integer;
    class function GetInstance: TPdfLibrary; static;
  public
    class constructor Create;
    class destructor Destroy;

    /// <summary>
    /// Initializes the PDFium library
    /// </summary>
    class procedure Initialize;

    /// <summary>
    /// Shuts down the PDFium library
    /// </summary>
    class procedure Finalize;

    /// <summary>
    /// Checks if the library is initialized
    /// </summary>
    class function IsInitialized: Boolean;

    /// <summary>
    /// Singleton instance
    /// </summary>
    class property Instance: TPdfLibrary read GetInstance;
  end;

implementation

uses
  {$IFDEF MSWINDOWS}
  Winapi.Windows,
  {$ELSE}
  Posix.Fcntl,
  Posix.Stdio,
  Posix.SysStat,
  Posix.Unistd,
  {$ENDIF}
  System.Math;

function ConvertPDFCoordsToCanvas(PDFRect: TRectF; PageHeight: Double; CanvasDPI: Integer = 96): TRectF;
var
  PointsToPixels: Double;
begin
  PointsToPixels := CanvasDPI / 72.0; // 72 points per inch

  Result.Left := PDFRect.Left * PointsToPixels;
  Result.Right := PDFRect.Right * PointsToPixels;

  Result.Top := (PageHeight - PDFRect.Top) * PointsToPixels;
  Result.Bottom := (PageHeight - PDFRect.Bottom) * PointsToPixels;
end;

function ConvertCanvasCoordsToPDF(const CanvasRect: TRectF; PageHeight: Double; CanvasDPI: Integer = 96): TRectF;
var
  PixelsToPoints: Double;
begin
  PixelsToPoints := 72.0 / CanvasDPI;

  Result.Left := CanvasRect.Left * PixelsToPoints;
  Result.Right := CanvasRect.Right * PixelsToPoints;

  Result.Top := PageHeight - (CanvasRect.Bottom * PixelsToPoints);
  Result.Bottom := PageHeight - (CanvasRect.Top * PixelsToPoints);
end;

{ TPdfStreamAdapter }

constructor TPdfStreamAdapter.Create(AStream: TStream; AOwnsStream: Boolean);
begin
  inherited Create;
  FStream := AStream;
  FOwnsStream := AOwnsStream;

  // Initialize FPDF_FILEACCESS structure
  FFileAccess.m_FileLen := FStream.Size;
  FFileAccess.m_GetBlock := GetBlockCallback;
  FFileAccess.m_Param := Self;  // Pass Self as user data to callback
end;

destructor TPdfStreamAdapter.Destroy;
begin
  if FOwnsStream then
    FStream.Free;
  inherited;
end;

class function TPdfStreamAdapter.GetBlockCallback(param: Pointer; position: FPDF_DWORD;
  pBuf: PByte; size: FPDF_DWORD): Integer;
var
  LAdapter: TPdfStreamAdapter;
  LBytesRead: Int64;
begin
  Result := 0;  // Default: error

  if param = nil then
    Exit;

  LAdapter := TPdfStreamAdapter(param);

  try
    // Seek to requested position
    LAdapter.FStream.Position := position;

    // Read requested block
    LBytesRead := LAdapter.FStream.Read(pBuf^, size);

    // Return success if we read the expected amount
    if LBytesRead = Int64(size) then
      Result := 1  // Success
    else
      Result := 0; // Error: couldn't read full block
  except
    // Any exception = error
    Result := 0;
  end;
end;

{ TPdfLibrary }

class constructor TPdfLibrary.Create;
begin
  FInstance := nil;
  FInitialized := False;
  FReferenceCount := 0;
end;

class destructor TPdfLibrary.Destroy;
begin
  if FInitialized then
    Finalize;
  FreeAndNil(FInstance);
end;

class function TPdfLibrary.GetInstance: TPdfLibrary;
begin
  if FInstance = nil then
    FInstance := TPdfLibrary.Create;
  Result := FInstance;
end;

class procedure TPdfLibrary.Initialize;
begin
  if not FInitialized then
  begin
    FPDF_InitLibrary;
    FInitialized := True;
  end;
  Inc(FReferenceCount);
end;

class procedure TPdfLibrary.Finalize;
begin
  Dec(FReferenceCount);
  if (FReferenceCount <= 0) and FInitialized then
  begin
    FPDF_DestroyLibrary;
    FInitialized := False;
    FReferenceCount := 0;
  end;
end;

class function TPdfLibrary.IsInitialized: Boolean;
begin
  Result := FInitialized;
end;

{ TPdfDocument }

constructor TPdfDocument.Create;
begin
  inherited Create;
  FHandle := nil;
  FPageCount := 0;
  FFileName := '';
  FStreamAdapter := nil;
  FPages := nil;
  FForm := nil;
  FRenderFormFields := True;
  TPdfLibrary.Initialize;
end;

destructor TPdfDocument.Destroy;
begin
  Close;
  TPdfLibrary.Finalize;
  inherited;
end;

function TPdfDocument.GetPage(AIndex: Integer): TPdfPage;
begin
  if not IsLoaded then
    raise EPdfPageException.Create('No document loaded');

  if (AIndex < 0) or (AIndex >= FPageCount) then
    raise EPdfPageException.CreateFmt('Page index out of range: %d (valid range: 0-%d)',
      [AIndex, FPageCount - 1]);

  // Lazy creation: only create page instance on first access
  if FPages[AIndex] = nil then
    FPages[AIndex] := TPdfPage.Create(Self, AIndex);

  Result := FPages[AIndex];
end;

procedure TPdfDocument.LoadFromFile(const AFileName: string; const APassword: string = '');
var
  LPasswordAnsi: AnsiString;
  LFilePathUtf8: UTF8String;
  LError: FPDF_DWORD;
begin
  Close;

  if not FileExists(AFileName) then
    raise EPdfLoadException.CreateFmt('File not found: %s', [AFileName]);

  LFilePathUtf8 := UTF8String(AFileName);
  if APassword <> '' then
    LPasswordAnsi := AnsiString(APassword)
  else
    LPasswordAnsi := '';

  FHandle := FPDF_LoadDocument(FPDF_STRING(PAnsiChar(LFilePathUtf8)), FPDF_BYTESTRING(PAnsiChar(LPasswordAnsi)));

  if FHandle = nil then
  begin
    LError := FPDF_GetLastError;
    raise EPdfLoadException.CreateFmt('Failed to load PDF: %s (%s)', [AFileName, FPDF_ErrorToString(LError)]);
  end;

  FFileName := AFileName;
  FPageCount := FPDF_GetPageCount(FHandle);
  SetLength(FPages, FPageCount);
end;

procedure TPdfDocument.LoadFromStream(AStream: TStream; AOwnsStream: Boolean; const APassword: string);
var
  LPasswordAnsi: AnsiString;
  LError: FPDF_DWORD;
begin
  Close;

  if AStream = nil then
    raise EPdfLoadException.Create('Stream is nil');

  // Create stream adapter for PDFium's custom file access
  FStreamAdapter := TPdfStreamAdapter.Create(AStream, AOwnsStream);

  if APassword <> '' then
    LPasswordAnsi := AnsiString(APassword)
  else
    LPasswordAnsi := '';

  // Load using custom document API - enables true streaming!
  FHandle := FPDF_LoadCustomDocument(@FStreamAdapter.FFileAccess, FPDF_BYTESTRING(PAnsiChar(LPasswordAnsi)));

  if FHandle = nil then
  begin
    LError := FPDF_GetLastError;
    FreeAndNil(FStreamAdapter);  // Clean up on error
    raise EPdfLoadException.CreateFmt('Failed to load PDF from stream: %s', [FPDF_ErrorToString(LError)]);
  end;

  FFileName := '';
  FPageCount := FPDF_GetPageCount(FHandle);
  SetLength(FPages, FPageCount);
end;

procedure TPdfDocument.Close;
var
  I: Integer;
begin
  // Free all cached page instances before closing the document
  for I := 0 to High(FPages) do
    FreeAndNil(FPages[I]);
  FPages := nil;

  // The form environment must be gone before the document is closed
  FreeAndNil(FForm);

  if FHandle <> nil then
  begin
    FPDF_CloseDocument(FHandle);
    FHandle := nil;
    FPageCount := 0;
    FFileName := '';
  end;
  FreeAndNil(FStreamAdapter);
end;

function TPdfDocument.IsLoaded: Boolean;
begin
  Result := FHandle <> nil;
end;

function TPdfDocument.GetPageByIndex(AIndex: Integer): TPdfPage;
begin
  if not IsLoaded then
    raise EPdfPageException.Create('No document loaded');

  if (AIndex < 0) or (AIndex >= FPageCount) then
    raise EPdfPageException.CreateFmt('Page index out of range: %d (valid range: 0-%d)', [AIndex, FPageCount - 1]);

  Result := TPdfPage.Create(Self, AIndex);
end;

function TPdfDocument.GetFileVersion: Integer;
var
  LVersion: Integer;
begin
  Result := 0;
  if IsLoaded then
  begin
    if FPDF_BoolToBoolean(FPDF_GetFileVersion(FHandle, LVersion)) then
      Result := LVersion;
  end;
end;

function TPdfDocument.GetFileVersionString: string;
var
  LVersion: Integer;
begin
  LVersion := GetFileVersion;
  if LVersion > 0 then
    Result := Format('%d.%d', [LVersion div 10, LVersion mod 10])
  else
    Result := 'Unknown';
end;

function TPdfDocument.GetMetadata(const ATag: string): string;
var
  LBufLen: FPDF_DWORD;
  LBuffer: array of WideChar;
  LTagAnsi: AnsiString;
begin
  Result := '';
  if not IsLoaded then
    Exit;

  LTagAnsi := AnsiString(ATag);

  // Get required buffer size
  LBufLen := FPDF_GetMetaText(FHandle, FPDF_BYTESTRING(PAnsiChar(LTagAnsi)), nil, 0);
  if LBufLen <= 2 then // Empty or just null terminator
    Exit;

  // Allocate buffer and get metadata (UTF-16LE encoded)
  SetLength(LBuffer, LBufLen div 2);
  FPDF_GetMetaText(FHandle, FPDF_BYTESTRING(PAnsiChar(LTagAnsi)), @LBuffer[0], LBufLen);

  // Convert to string (remove null terminator)
  Result := string(PWideChar(@LBuffer[0])).Trim;
end;

function TPdfDocument.GetPdfAInfo: string;
var
  LProducer: string;
  LCreator: string;
  LSubject: string;
begin
  Result := '';
  if not IsLoaded then
    Exit;

  // Check Producer and Creator metadata for PDF/A information
  LProducer := GetMetadata('Producer');
  LCreator := GetMetadata('Creator');
  LSubject := GetMetadata('Subject');

  // Look for PDF/A markers in metadata
  if LProducer.ToUpper.Contains('PDF/A') then
  begin
    // Try to extract version (e.g., "PDF/A-1b", "PDF/A-2u", "PDF/A-3")
    if LProducer.ToUpper.Contains('PDF/A-1') then
      Result := 'PDF/A-1'
    else if LProducer.ToUpper.Contains('PDF/A-2') then
      Result := 'PDF/A-2'
    else if LProducer.ToUpper.Contains('PDF/A-3') then
      Result := 'PDF/A-3'
    else if LProducer.ToUpper.Contains('PDF/A-4') then
      Result := 'PDF/A-4'
    else
      Result := 'PDF/A';
  end
  else if LCreator.ToUpper.Contains('PDF/A') then
  begin
    if LCreator.ToUpper.Contains('PDF/A-1') then
      Result := 'PDF/A-1'
    else if LCreator.ToUpper.Contains('PDF/A-2') then
      Result := 'PDF/A-2'
    else if LCreator.ToUpper.Contains('PDF/A-3') then
      Result := 'PDF/A-3'
    else if LCreator.ToUpper.Contains('PDF/A-4') then
      Result := 'PDF/A-4'
    else
      Result := 'PDF/A';
  end
  else if LSubject.ToUpper.Contains('PDF/A') then
  begin
    if LSubject.ToUpper.Contains('PDF/A-1') then
      Result := 'PDF/A-1'
    else if LSubject.ToUpper.Contains('PDF/A-2') then
      Result := 'PDF/A-2'
    else if LSubject.ToUpper.Contains('PDF/A-3') then
      Result := 'PDF/A-3'
    else if LSubject.ToUpper.Contains('PDF/A-4') then
      Result := 'PDF/A-4'
    else
      Result := 'PDF/A';
  end;
end;

type
  // PDFium passes the FPDF_FILEWRITE pointer back to WriteBlock, so the
  // record doubles as a pointer to the whole writer
  TPdfStreamWriter = record
    FileWrite: FPDF_FILEWRITE;
    Stream: TStream;
    // Not every PDFium version stops at a failed WriteBlock, so the
    // failure is remembered here
    Failed: Boolean;
  end;
  PPdfStreamWriter = ^TPdfStreamWriter;

function StreamWriteBlock(AThis: PFPDF_FILEWRITE; AData: Pointer; ASize: FPDF_DWORD): Integer; cdecl;
begin
  Result := 0;
  try
    if ASize > 0 then
      PPdfStreamWriter(AThis)^.Stream.WriteBuffer(AData^, Integer(ASize));
    Result := 1;
  except
    // Exceptions must not unwind into PDFium; zero reports the failure
    PPdfStreamWriter(AThis)^.Failed := True;
  end;
end;

function TPdfDocument.SaveWithFlags(AStream: TStream; AMode: TPdfSaveMode;
  AFileVersion: Integer): Boolean;
var
  LWriter: TPdfStreamWriter;
  LFlags: FPDF_DWORD;
begin
  case AMode of
    psmIncremental:
      LFlags := FPDF_INCREMENTAL;
    psmRemoveSecurity:
      LFlags := FPDF_REMOVE_SECURITY;
  else
    LFlags := FPDF_NO_INCREMENTAL;
  end;
  LWriter.FileWrite.Version := 1;
  LWriter.FileWrite.WriteBlock := StreamWriteBlock;
  LWriter.Stream := AStream;
  LWriter.Failed := False;
  if AFileVersion > 0 then
    Result := FPDF_BoolToBoolean(FPDF_SaveWithVersion(FHandle, @LWriter.FileWrite, LFlags, AFileVersion))
  else
    Result := FPDF_BoolToBoolean(FPDF_SaveAsCopy(FHandle, @LWriter.FileWrite, LFlags));
  Result := Result and not LWriter.Failed;
end;

procedure TPdfDocument.SaveToStream(AStream: TStream; AMode: TPdfSaveMode; AFileVersion: Integer);
begin
  if not IsLoaded then
    raise EPdfSaveException.Create('No document loaded');
  // Commits an edit that is still in progress, so it ends up in the file
  if FForm <> nil then
    FForm.KillFocus;
  if not SaveWithFlags(AStream, AMode, AFileVersion) then
    raise EPdfSaveException.Create('Failed to save the document');
end;

procedure TPdfDocument.SaveToFile(const AFileName: string; AMode: TPdfSaveMode;
  AFileVersion: Integer);
var
  LTargetName: string;
  LTempName: string;
  LHandle: THandle;
  LStream: THandleStream;
  LReplaced: Boolean;
  LClosed: Boolean;
  LCloseError: Integer;
  {$IFNDEF MSWINDOWS}
  LTempNameUtf8: UTF8String;
  LTargetNameUtf8: UTF8String;
  {$ENDIF}
begin
  if not IsLoaded then
    raise EPdfSaveException.Create('No document loaded');
  LTargetName := ExpandFileName(AFileName);
  if (FFileName <> '') and SameFileName(ExpandFileName(FFileName), LTargetName) then
    raise EPdfSaveException.CreateFmt('Cannot save over the open source file: %s', [AFileName]);

  // A sibling file keeps the final replacement on the same filesystem.
  LTempName := ExtractFilePath(LTargetName) + 'dx-pdf-save-' + TGUID.NewGuid.ToString + '.tmp';
  {$IFDEF MSWINDOWS}
  LHandle := CreateFileW(PWideChar(LTempName), GENERIC_WRITE, 0, nil, CREATE_NEW,
    FILE_ATTRIBUTE_NORMAL, 0);
  {$ELSE}
  LTempNameUtf8 := UTF8String(LTempName);
  LTargetNameUtf8 := UTF8String(LTargetName);
  LHandle := Posix.Fcntl.open(PAnsiChar(LTempNameUtf8), O_WRONLY or O_CREAT or O_EXCL,
    S_IRUSR or S_IWUSR);
  {$ENDIF}
  {$IFDEF MSWINDOWS}
  if LHandle = INVALID_HANDLE_VALUE then
  {$ELSE}
  if Integer(LHandle) < 0 then
  {$ENDIF}
    raise EPdfSaveException.CreateFmt('Cannot create a temporary PDF for %s: %s',
      [AFileName, SysErrorMessage(GetLastOSError)]);

  LReplaced := False;
  LCloseError := 0;
  try
    try
      LStream := THandleStream.Create(LHandle);
      try
        SaveToStream(LStream, AMode, AFileVersion);
      finally
        LStream.Free;
      end;
    finally
      // THandleStream does not own the handle. Report a close error only
      // when the write itself succeeded, so it cannot hide a write error.
      {$IFDEF MSWINDOWS}
      LClosed := CloseHandle(LHandle);
      {$ELSE}
      LClosed := Posix.Unistd.close(Integer(LHandle)) = 0;
      {$ENDIF}
      if not LClosed then
        LCloseError := GetLastOSError;
    end;
    if not LClosed then
      raise EPdfSaveException.CreateFmt('Cannot close the temporary PDF for %s: %s',
        [AFileName, SysErrorMessage(LCloseError)]);

    {$IFDEF MSWINDOWS}
    LReplaced := MoveFileExW(PWideChar(LTempName), PWideChar(LTargetName),
      MOVEFILE_REPLACE_EXISTING);
    {$ELSE}
    LReplaced := Posix.Stdio.rename(PAnsiChar(LTempNameUtf8), PAnsiChar(LTargetNameUtf8)) = 0;
    {$ENDIF}
    if not LReplaced then
      raise EPdfSaveException.CreateFmt('Cannot replace PDF %s: %s',
        [AFileName, SysErrorMessage(GetLastOSError)]);
  finally
    if not LReplaced then
      System.SysUtils.DeleteFile(LTempName);
  end;
end;

function TPdfDocument.GetFormType: TPdfFormType;
begin
  Result := pftNone;
  if not IsLoaded then
    Exit;
  case FPDF_GetFormType(FHandle) of
    FORMTYPE_ACRO_FORM:
      Result := pftAcroForm;
    FORMTYPE_XFA_FULL:
      Result := pftXfaFull;
    FORMTYPE_XFA_FOREGROUND:
      Result := pftXfaForeground;
  end;
end;

function TPdfDocument.HasForm: Boolean;
begin
  Result := GetFormType <> pftNone;
end;

function TPdfDocument.IsFormActive: Boolean;
begin
  Result := FForm <> nil;
end;

function TPdfDocument.GetForm: TPdfForm;
var
  LPage: TPdfPage;
begin
  if not IsLoaded then
    raise EPdfFormException.Create('No document loaded');
  if FForm = nil then
  begin
    FForm := TPdfForm.Create(Self);
    // Pages loaded before the form environment existed
    for LPage in FPages do
      if LPage <> nil then
        FForm.AttachPage(LPage);
  end;
  Result := FForm;
end;

{ TPdfPage }

procedure TPdfPage.AddSearchNotify(ASearch: TSearchNotify);
begin
  FSearchNotifies.Add(ASearch);
end;

function TPdfPage.CountRects(const AStartIndex, ACount: Integer): Integer;
begin
  Result := FPDFText_CountRects(FHandleText, AStartIndex, ACount);
end;

constructor TPdfPage.Create(ADocument: TPdfDocument; APageIndex: Integer);
begin
  inherited Create;
  FSearchNotifies := TList<TSearchNotify>.Create;
  FDocument := ADocument;
  FPageIndex := APageIndex;

  FHandle := FPDF_LoadPage(FDocument.Handle, FPageIndex);
  if FHandle = nil then
    raise EPdfPageException.CreateFmt('Failed to load page %d', [FPageIndex]);
  FHandleText := FPDFText_LoadPage(FHandle);
  if FHandleText = nil then
    raise EPdfPageException.CreateFmt('Failed to load text page %d', [FPageIndex]);

  FWidth := FPDF_GetPageWidth(FHandle);
  FHeight := FPDF_GetPageHeight(FHandle);

  if FDocument.FForm <> nil then
    FDocument.FForm.AttachPage(Self);
end;

destructor TPdfPage.Destroy;
begin
  // Form fields and the form registration go before the page handle
  FreeFormFields;
  if FForm <> nil then
    FForm.DetachPage(Self);
  if FHandleText <> nil then
    FPDFText_ClosePage(FHandleText);
  if FHandle <> nil then
    FPDF_ClosePage(FHandle);
  // Notify search instancies
  for var Notify in FSearchNotifies do
    Notify();
  FSearchNotifies.Free;
  inherited;
end;

function TPdfPage.GetCharCount: Integer;
begin
  Result := FPDFText_CountChars(FHandleText);
end;

function TPdfPage.GetText(AStartIndex: Integer; ACount: Integer): string;
var
  LBuffer: array of WideChar;
begin
  SetLength(LBuffer, ACount + 1);
  FPDFText_GetText(FHandleText, AStartIndex, ACount, @LBuffer[0]);
  Result := string(PWideChar(@LBuffer[0]));
end;

function TPdfPage.FindStart(const AFindwhat: string; const AFlags: FPDF_DWORD; const AStartIndex: Integer): IPageSearch;
begin
  Result := TPageSearch.Create(Self, AFindwhat, AFlags, AStartIndex);
end;

function TPdfPage.GetBoundedText(const ARect: TRectF; const ABuffer: string): Integer;
begin
  var FRect := ConvertCanvasCoordsToPDF(ARect, Height);
  Result := FPDFText_GetBoundedText(FHandleText, FRect.Left, FRect.Top, FRect.Right, FRect.Bottom, PWideChar(ABuffer), ABuffer.Length);
end;

function TPdfPage.GetCharBox(const AIndex: Integer): TRectF;
var
  Left, Right, Bottom, Top: Double;
begin
  FPDFText_GetCharBox(FHandleText, AIndex, Left, Right, Bottom, Top);
  Result := ConvertPDFCoordsToCanvas(TRectF.Create(Left, Top, Right, Bottom), Height);
end;

function TPdfPage.GetCharIndexAtPos(const AX, AY, AXTolerance, AYTolerance: Double): Integer;
begin
  Result := FPDFText_GetCharIndexAtPos(FHandleText, AX, AY, AXTolerance, AYTolerance);
end;

function TPdfPage.CharIndexNearPos(const AX, AY, AXTolerance, AYTolerance: Double;
  const AMaxDistance: Double): Integer;
var
  I, LCount: Integer;
  LLeft, LRight, LBottom, LTop: Double;
  LBestDist, LDist, LCenterX, LCenterY, LMaxDist2: Double;
begin
  Result := GetCharIndexAtPos(AX, AY, AXTolerance, AYTolerance);
  if Result >= 0 then
    Exit;

  Result := -1;
  LCount := GetCharCount;
  if LCount <= 0 then
    Exit;

  if AMaxDistance < 0 then
    LMaxDist2 := MaxDouble
  else
    LMaxDist2 := AMaxDistance * AMaxDistance;
  LBestDist := LMaxDist2;

  for I := 0 to LCount - 1 do
  begin
    // FPDFText_GetCharBox order is left, right, bottom, top (PDF Y up).
    if not FPDFText_GetCharBox(FHandleText, I, LLeft, LRight, LBottom, LTop) then
      Continue;
    LCenterX := (LLeft + LRight) * 0.5;
    LCenterY := (LBottom + LTop) * 0.5;
    LDist := Sqr(LCenterX - AX) + Sqr(LCenterY - AY);
    if LDist <= LBestDist then
    begin
      LBestDist := LDist;
      Result := I;
    end;
  end;
end;

function TPdfPage.GetUnicode(const AIndex: Integer): Cardinal;
begin
  if (AIndex < 0) or (AIndex >= GetCharCount) then
    Result := 0
  else
    Result := FPDFText_GetUnicode(FHandleText, AIndex);
end;

function TPdfPage.GetCharRect(const AIndex: Integer; var ARect: TRectF): Boolean;
var
  Left, Right, Bottom, Top: Double;
begin
  Result := FPDFText_GetRect(FHandleText, AIndex, Left, Top, Right, Bottom);
  ARect := ConvertPDFCoordsToCanvas(TRectF.Create(Left, Top, Right, Bottom), Height);
end;

function TPdfPage.GetRect(const ARectIndex: Integer; out ARect: TRectF): Boolean;
var
  LLeft, LTop, LRight, LBottom: Double;
begin
  LLeft := 0;
  LTop := 0;
  LRight := 0;
  LBottom := 0;
  Result := FPDFText_GetRect(FHandleText, ARectIndex, LLeft, LTop, LRight, LBottom);
  if Result then
  begin
    // Keep PDFium's orientation: Top is the larger PDF Y.
    ARect.Left := LLeft;
    ARect.Top := LTop;
    ARect.Right := LRight;
    ARect.Bottom := LBottom;
  end
  else
    ARect := TRectF.Empty;
end;

function TPdfPage.DeviceToPage(AStartX, AStartY, ASizeX, ASizeY, ARotate, ADeviceX, ADeviceY: Integer;
  out APageX, APageY: Double): Boolean;
begin
  APageX := 0;
  APageY := 0;
  if FHandle = nil then
    Exit(False);
  Result := FPDF_BoolToBoolean(FPDF_DeviceToPage(FHandle, AStartX, AStartY, ASizeX, ASizeY, ARotate,
    ADeviceX, ADeviceY, APageX, APageY));
end;

function TPdfPage.PageToDevice(AStartX, AStartY, ASizeX, ASizeY, ARotate: Integer;
  APageX, APageY: Double; out ADeviceX, ADeviceY: Integer): Boolean;
begin
  ADeviceX := 0;
  ADeviceY := 0;
  if FHandle = nil then
    Exit(False);
  Result := FPDF_BoolToBoolean(FPDF_PageToDevice(FHandle, AStartX, AStartY, ASizeX, ASizeY, ARotate,
    APageX, APageY, ADeviceX, ADeviceY));
end;

function TPdfPage.GetRotation: Integer;
begin
  Result := FPDFPage_GetRotation(FHandle);
end;

procedure TPdfPage.RemoveSearchNotify(ASearch: TSearchNotify);
begin
  FSearchNotifies.Remove(ASearch);
end;

procedure TPdfPage.LoadFormFields;
var
  LForm: TPdfForm;
  LIndex: Integer;
  LAnnot: FPDF_ANNOTATION;
  LType: Integer;
begin
  if FFormFields <> nil then
    Exit;
  LForm := FDocument.Form;
  LForm.AttachPage(Self);
  FFormFields := TObjectList<TPdfFormField>.Create(True);
  for LIndex := 0 to FPDFPage_GetAnnotCount(FHandle) - 1 do
  begin
    LAnnot := FPDFPage_GetAnnot(FHandle, LIndex);
    if LAnnot = nil then
      Continue;
    // -1 for annotations that are not form widgets
    LType := FPDFAnnot_GetFormFieldType(LForm.Handle, LAnnot);
    if (LType > FPDF_FORMFIELD_UNKNOWN) and (LType <= FPDF_FORMFIELD_SIGNATURE) then
      FFormFields.Add(TPdfFormField.Create(Self, LIndex, LAnnot, TPdfFormFieldType(LType)))
    else
      FPDFPage_CloseAnnot(LAnnot);
  end;
end;

procedure TPdfPage.FreeFormFields;
begin
  FreeAndNil(FFormFields);
end;

function TPdfPage.GetFormFieldCount: Integer;
begin
  LoadFormFields;
  Result := FFormFields.Count;
end;

function TPdfPage.GetFormField(AIndex: Integer): TPdfFormField;
begin
  LoadFormFields;
  if (AIndex < 0) or (AIndex >= FFormFields.Count) then
    raise EPdfFormException.CreateFmt('Form field index out of range: %d (valid range: 0-%d)',
      [AIndex, FFormFields.Count - 1]);
  Result := FFormFields[AIndex];
end;

function TPdfPage.FindFormField(const AName: string): TPdfFormField;
var
  LField: TPdfFormField;
begin
  LoadFormFields;
  for LField in FFormFields do
    if LField.Name = AName then
      Exit(LField);
  Result := nil;
end;

procedure TPdfPage.DrawFormFields(ABitmap: FPDF_BITMAP; AStartX, AStartY, ASizeX, ASizeY,
  ARotate, AFlags: Integer);
begin
  if (FHandle = nil) or (ABitmap = nil) then
    Exit;
  if FForm = nil then
  begin
    if not (FDocument.RenderFormFields and FDocument.HasForm) then
      Exit;
    FDocument.Form.AttachPage(Self);
  end;
  FPDF_FFLDraw(FForm.Handle, ABitmap, FHandle, AStartX, AStartY, ASizeX, ASizeY, ARotate, AFlags);
end;

{ TPdfFormField }

type
  TFormFieldTextGetter = function(Form: FPDF_FORMHANDLE; Annotation: FPDF_ANNOTATION;
    Buffer: PWideChar; BufferBytes: FPDF_DWORD): FPDF_DWORD; cdecl;

// Two-step read: ask for the size in bytes (including the terminating
// zero), then fill a buffer of that size
function ReadFormFieldText(AGetter: TFormFieldTextGetter; AForm: FPDF_FORMHANDLE;
  AAnnotation: FPDF_ANNOTATION): string;
var
  LBytes: FPDF_DWORD;
  LBuffer: TArray<WideChar>;
begin
  Result := '';
  LBytes := AGetter(AForm, AAnnotation, nil, 0);
  if LBytes <= SizeOf(WideChar) then
    Exit;
  SetLength(LBuffer, LBytes div SizeOf(WideChar));
  AGetter(AForm, AAnnotation, @LBuffer[0], LBytes);
  SetString(Result, PWideChar(@LBuffer[0]), Length(LBuffer) - 1);
end;

constructor TPdfFormField.Create(APage: TPdfPage; AAnnotIndex: Integer; AHandle: FPDF_ANNOTATION;
  AFieldType: TPdfFormFieldType);
begin
  inherited Create;
  FPage := APage;
  FAnnotIndex := AAnnotIndex;
  FHandle := AHandle;
  FFieldType := AFieldType;
end;

destructor TPdfFormField.Destroy;
begin
  if FHandle <> nil then
    FPDFPage_CloseAnnot(FHandle);
  inherited;
end;

function TPdfFormField.GetFormHandle: FPDF_FORMHANDLE;
begin
  if FPage.FForm = nil then
    raise EPdfFormException.Create('Form environment is not active');
  Result := FPage.FForm.Handle;
end;

function TPdfFormField.GetName: string;
begin
  Result := ReadFormFieldText(FPDFAnnot_GetFormFieldName, GetFormHandle, FHandle);
end;

function TPdfFormField.GetValue: string;
begin
  Result := ReadFormFieldText(FPDFAnnot_GetFormFieldValue, GetFormHandle, FHandle);
end;

function TPdfFormField.BeginEdit: FPDF_FORMHANDLE;
begin
  Result := GetFormHandle;
  if not FPDF_BoolToBoolean(FORM_SetFocusedAnnot(Result, FHandle)) then
    raise EPdfFormException.CreateFmt('Form field "%s" could not be focused', [Name]);
end;

procedure TPdfFormField.EndEdit(AForm: FPDF_FORMHANDLE);
begin
  // Killing the focus commits the edit into the field value
  FORM_ForceToKillFocus(AForm);
end;

procedure TPdfFormField.RequireWritable;
begin
  if IsReadOnly then
    raise EPdfFormException.CreateFmt('Form field "%s" is read-only', [Name]);
end;

procedure TPdfFormField.RequireChoiceField;
begin
  if not (FFieldType in [fftComboBox, fftListBox]) then
    raise EPdfFormException.CreateFmt('Form field "%s" is not a combo box or list box', [Name]);
end;

procedure TPdfFormField.SetValue(const AValue: string);
var
  LForm: FPDF_FORMHANDLE;
begin
  // Text fields and combo boxes that allow typing own an edit control
  if not ((FFieldType = fftTextField) or
    ((FFieldType = fftComboBox) and ((GetFlags and FPDF_FORMFLAG_CHOICE_EDIT) <> 0))) then
    raise EPdfFormException.CreateFmt('Form field "%s" does not accept text', [Name]);
  RequireWritable;

  LForm := BeginEdit;
  try
    // Returns False for an empty field; the replace below still works then
    FORM_SelectAllText(LForm, FPage.Handle);
    FORM_ReplaceSelection(LForm, FPage.Handle, FPDF_WIDESTRING(PWideChar(AValue)));
  finally
    EndEdit(LForm);
  end;
end;

function TPdfFormField.GetChecked: Boolean;
begin
  if not (FFieldType in [fftCheckBox, fftRadioButton]) then
    raise EPdfFormException.CreateFmt('Form field "%s" is not a check box or radio button', [Name]);
  Result := FPDF_BoolToBoolean(FPDFAnnot_IsChecked(GetFormHandle, FHandle));
end;

procedure TPdfFormField.SetChecked(AValue: Boolean);
var
  LForm: FPDF_FORMHANDLE;
  LRect: TRectF;
  LX, LY: Double;
begin
  if GetChecked = AValue then
    Exit;
  RequireWritable;
  if (FFieldType = fftRadioButton) and not AValue then
    raise EPdfFormException.CreateFmt(
      'Radio button "%s" cannot be unchecked, check another button of the group', [Name]);

  // PDFium has no setter for the state. A click in the middle of the widget
  // does what a user would do, including the radio group logic.
  LRect := GetRect;
  LX := (LRect.Left + LRect.Right) / 2;
  LY := (LRect.Top + LRect.Bottom) / 2;
  LForm := GetFormHandle;
  try
    FORM_OnLButtonDown(LForm, FPage.Handle, 0, LX, LY);
    FORM_OnLButtonUp(LForm, FPage.Handle, 0, LX, LY);
  finally
    EndEdit(LForm);
  end;
  if GetChecked <> AValue then
    raise EPdfFormException.CreateFmt('The state of form field "%s" could not be changed', [Name]);
end;

function TPdfFormField.GetOptionCount: Integer;
begin
  RequireChoiceField;
  // -1 means there is no option list
  Result := Max(0, FPDFAnnot_GetOptionCount(GetFormHandle, FHandle));
end;

function TPdfFormField.GetOption(AIndex: Integer): string;
var
  LBytes: FPDF_DWORD;
  LBuffer: TArray<WideChar>;
begin
  if (AIndex < 0) or (AIndex >= GetOptionCount) then
    raise EPdfFormException.CreateFmt('Option index out of range: %d (valid range: 0-%d)',
      [AIndex, GetOptionCount - 1]);
  Result := '';
  LBytes := FPDFAnnot_GetOptionLabel(GetFormHandle, FHandle, AIndex, nil, 0);
  if LBytes <= SizeOf(WideChar) then
    Exit;
  SetLength(LBuffer, LBytes div SizeOf(WideChar));
  FPDFAnnot_GetOptionLabel(GetFormHandle, FHandle, AIndex, @LBuffer[0], LBytes);
  SetString(Result, PWideChar(@LBuffer[0]), Length(LBuffer) - 1);
end;

function TPdfFormField.GetIsMultiSelect: Boolean;
begin
  Result := (FFieldType = fftListBox) and ((GetFlags and FPDF_FORMFLAG_CHOICE_MULTI_SELECT) <> 0);
end;

function TPdfFormField.IsOptionSelected(AIndex: Integer): Boolean;
begin
  if (AIndex < 0) or (AIndex >= GetOptionCount) then
    raise EPdfFormException.CreateFmt('Option index out of range: %d (valid range: 0-%d)',
      [AIndex, GetOptionCount - 1]);
  Result := FPDF_BoolToBoolean(FPDFAnnot_IsOptionSelected(GetFormHandle, FHandle, AIndex));
end;

procedure TPdfFormField.SetOptionSelected(AIndex: Integer; ASelected: Boolean);
var
  LForm: FPDF_FORMHANDLE;
begin
  if (AIndex < 0) or (AIndex >= GetOptionCount) then
    raise EPdfFormException.CreateFmt('Option index out of range: %d (valid range: 0-%d)',
      [AIndex, GetOptionCount - 1]);
  RequireWritable;
  if IsOptionSelected(AIndex) = ASelected then
    Exit;

  LForm := BeginEdit;
  try
    if not FPDF_BoolToBoolean(FORM_SetIndexSelected(LForm, FPage.Handle, AIndex,
      BooleanToFPDF_Bool(ASelected))) then
      raise EPdfFormException.CreateFmt('Option %d of form field "%s" could not be changed',
        [AIndex, Name]);
  finally
    EndEdit(LForm);
  end;
end;

function TPdfFormField.GetSelectedIndex: Integer;
var
  I: Integer;
begin
  for I := 0 to GetOptionCount - 1 do
    if IsOptionSelected(I) then
      Exit(I);
  Result := -1;
end;

procedure TPdfFormField.SetSelectedIndex(AValue: Integer);
var
  I: Integer;
begin
  if (AValue < -1) or (AValue >= GetOptionCount) then
    raise EPdfFormException.CreateFmt('Option index out of range: %d (valid range: -1-%d)',
      [AValue, GetOptionCount - 1]);
  RequireWritable;
  if (AValue = -1) and (FFieldType = fftComboBox) then
    raise EPdfFormException.CreateFmt('Combo box "%s" always keeps one option selected', [Name]);
  for I := 0 to GetOptionCount - 1 do
    if (I <> AValue) and IsOptionSelected(I) and (FFieldType = fftListBox) then
      SetOptionSelected(I, False);
  if AValue >= 0 then
    SetOptionSelected(AValue, True);
end;

function TPdfFormField.GetFlags: Integer;
begin
  Result := FPDFAnnot_GetFormFieldFlags(GetFormHandle, FHandle);
end;

function TPdfFormField.GetIsReadOnly: Boolean;
begin
  Result := (GetFlags and FPDF_FORMFLAG_READONLY) <> 0;
end;

function TPdfFormField.GetIsRequired: Boolean;
begin
  Result := (GetFlags and FPDF_FORMFLAG_REQUIRED) <> 0;
end;

function TPdfFormField.GetRect: TRectF;
var
  LRect: FS_RECTF;
begin
  if not FPDF_BoolToBoolean(FPDFAnnot_GetRect(FHandle, @LRect)) then
    Exit(TRectF.Empty);
  Result.Left := LRect.Left;
  Result.Top := LRect.Top;
  Result.Right := LRect.Right;
  Result.Bottom := LRect.Bottom;
end;

{ TPdfForm }

constructor TPdfForm.Create(ADocument: TPdfDocument);
begin
  inherited Create;
  FDocument := ADocument;
  FPages := TList<TPdfPage>.Create;
  FInvalidateListeners := TList<TPdfFormInvalidateEvent>.Create;
  // PDFium null-checks every callback, so only the ones we use are set
  FillChar(FFillInfo, SizeOf(FFillInfo), 0);
  FFillInfo.Info.Version := 1;
  FFillInfo.Info.Invalidate := InvalidateCallback;
  FFillInfo.Info.OnChange := ChangeCallback;
  FFillInfo.Form := Self;
  FHandle := FPDFDOC_InitFormFillEnvironment(FDocument.Handle, @FFillInfo.Info);
  if FHandle = nil then
    raise EPdfFormException.Create('Failed to initialize the form fill environment');
end;

destructor TPdfForm.Destroy;
var
  LPage: TPdfPage;
begin
  if FPages <> nil then
  begin
    for LPage in FPages.ToArray do
      DetachPage(LPage);
    FPages.Free;
  end;
  if FHandle <> nil then
    FPDFDOC_ExitFormFillEnvironment(FHandle);
  FInvalidateListeners.Free;
  inherited;
end;

procedure TPdfForm.AttachPage(APage: TPdfPage);
begin
  if APage.FForm = Self then
    Exit;
  FORM_OnAfterLoadPage(APage.Handle, FHandle);
  APage.FForm := Self;
  FPages.Add(APage);
end;

procedure TPdfForm.DetachPage(APage: TPdfPage);
begin
  if APage.FForm <> Self then
    Exit;
  // Fields use the form handle, so they go with the registration
  APage.FreeFormFields;
  FORM_OnBeforeClosePage(APage.Handle, FHandle);
  APage.FForm := nil;
  FPages.Remove(APage);
end;

function TPdfForm.FindPage(AHandle: FPDF_PAGE): TPdfPage;
var
  LPage: TPdfPage;
begin
  for LPage in FPages do
    if LPage.Handle = AHandle then
      Exit(LPage);
  Result := nil;
end;

procedure TPdfForm.AddInvalidateListener(const AListener: TPdfFormInvalidateEvent);
begin
  FInvalidateListeners.Add(AListener);
end;

procedure TPdfForm.RemoveInvalidateListener(const AListener: TPdfFormInvalidateEvent);
begin
  FInvalidateListeners.Remove(AListener);
end;

function TPdfForm.KillFocus: Boolean;
begin
  Result := FPDF_BoolToBoolean(FORM_ForceToKillFocus(FHandle));
end;

class procedure TPdfForm.InvalidateCallback(AInfo: PFPDF_FORMFILLINFO; APage: FPDF_PAGE;
  ALeft, ATop, ARight, ABottom: Double);
var
  LForm: TPdfForm;
  LRect: TRectF;
  LPage: TPdfPage;
  LListener: TPdfFormInvalidateEvent;
begin
  try
    LForm := PFormFillInfo(AInfo)^.Form;
    // PDFium passes FX_RECT order here: ATop can hold the smaller Y
    LRect.Left := Min(ALeft, ARight);
    LRect.Right := Max(ALeft, ARight);
    LRect.Top := Max(ATop, ABottom);
    LRect.Bottom := Min(ATop, ABottom);
    LPage := LForm.FindPage(APage);
    if Assigned(LForm.FOnInvalidate) then
      LForm.FOnInvalidate(LForm, LPage, LRect);
    // A snapshot, because a listener may add or remove listeners
    for LListener in LForm.FInvalidateListeners.ToArray do
      LListener(LForm, LPage, LRect);
  except
    // Exceptions must not unwind into PDFium
  end;
end;

class procedure TPdfForm.ChangeCallback(AInfo: PFPDF_FORMFILLINFO);
var
  LForm: TPdfForm;
begin
  try
    LForm := PFormFillInfo(AInfo)^.Form;
    if Assigned(LForm.FOnChange) then
      LForm.FOnChange(LForm);
  except
    // Exceptions must not unwind into PDFium
  end;
end;

{ TPageSearch }

constructor TPageSearch.Create(APage: TPdfPage; const AFindwhat: string; const AFlags: FPDF_DWORD; const AStartIndex: Integer);
begin
  inherited Create;
  FPage := APage;
  FHandleSearch := FPDFText_FindStart(FPage.FHandleText, PWideChar(AFindwhat), AFlags, AStartIndex);
  FNotify := NotifyHandle;
  FPage.AddSearchNotify(FNotify);
end;

destructor TPageSearch.Destroy;
begin
  if Assigned(FPage) then
    FPage.RemoveSearchNotify(FNotify);
  inherited;
end;

function TPageSearch.FindNext: Boolean;
begin
  if FPage = nil then
    Exit(False);
  Result := FPDFText_FindNext(FHandleSearch);
end;

function TPageSearch.FindPrev: Boolean;
begin
  if FPage = nil then
    Exit(False);
  Result := FPDFText_FindPrev(FHandleSearch);
end;

function TPageSearch.GetCount: Integer;
begin
  if FPage = nil then
    Exit(0);
  Result := FPDFText_GetSchCount(FHandleSearch);
end;

function TPageSearch.GetResultIndex: Integer;
begin
  if FPage = nil then
    Exit(0);
  Result := FPDFText_GetSchResultIndex(FHandleSearch);
end;

procedure TPageSearch.NotifyHandle;
begin
  FPage := nil;
end;

end.

