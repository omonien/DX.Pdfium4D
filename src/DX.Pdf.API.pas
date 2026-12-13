{*******************************************************************************
  Unit: DX.Pdf.API

  Part of DX Pdfium4D - Delphi Cross-Platform Wrapper für Pdfium
  https://github.com/omonien/DX-Pdfium4D

  Description:
    Platform-independent PDFium C-API bindings for Delphi.
    Provides low-level bindings to the PDFium library.
    For high-level object-oriented access, use DX.Pdf.Document instead.

  Based on:
    PDFium from https://pdfium.googlesource.com/pdfium/
    Binaries from https://github.com/bblanchon/pdfium-binaries

  Author: Olaf Monien
  Copyright (c) 2025 Olaf Monien
  License: MIT - see LICENSE file
*******************************************************************************}
unit DX.Pdf.API;

interface

uses
  System.SysUtils
  {$IFDEF MSWINDOWS}
  , Winapi.Windows
  {$ENDIF}
  ;

const
  // PDFium shared-library name per platform.
  // Note: on iOS, Delphi defines both MACOS and IOS, so IOS must be
  // checked first (or MACOS excluded for IOS) to avoid a duplicate
  // PDFIUM_DLL declaration.
  {$IFDEF MSWINDOWS}
  PDFIUM_DLL = 'pdfium.dll';
  {$ENDIF}
  {$IFDEF IOS}
  PDFIUM_DLL = 'libpdfium.dylib';
  {$ENDIF}
  {$IF DEFINED(MACOS) and not DEFINED(IOS)}
  PDFIUM_DLL = 'libpdfium.dylib';
  {$IFEND}
  {$IFDEF LINUX}
  PDFIUM_DLL = 'libpdfium.so';
  {$ENDIF}
  {$IFDEF ANDROID}
  PDFIUM_DLL = 'libpdfium.so';
  {$ENDIF}

  // Error codes
  FPDF_ERR_SUCCESS = 0;
  FPDF_ERR_UNKNOWN = 1;
  FPDF_ERR_FILE = 2;
  FPDF_ERR_FORMAT = 3;
  FPDF_ERR_PASSWORD = 4;
  FPDF_ERR_SECURITY = 5;
  FPDF_ERR_PAGE = 6;

  // Render flags
  FPDF_ANNOT = $01;
  FPDF_LCD_TEXT = $02;
  FPDF_NO_NATIVETEXT = $04;
  FPDF_GRAYSCALE = $08;
  FPDF_DEBUG_INFO = $80;
  FPDF_NO_CATCH = $100;
  FPDF_RENDER_LIMITEDIMAGECACHE = $200;
  FPDF_RENDER_FORCEHALFTONE = $400;
  FPDF_PRINTING = $800;
  FPDF_RENDER_NO_SMOOTHTEXT = $1000;
  FPDF_RENDER_NO_SMOOTHIMAGE = $2000;
  FPDF_RENDER_NO_SMOOTHPATH = $4000;
  FPDF_REVERSE_BYTE_ORDER = $10;

  // Page rotation
  FPDF_ROTATE_0 = 0;
  FPDF_ROTATE_90 = 1;
  FPDF_ROTATE_180 = 2;
  FPDF_ROTATE_270 = 3;

  // Bitmap formats
  FPDFBitmap_Unknown = 0;
  FPDFBitmap_Gray = 1;
  FPDFBitmap_BGR = 2;
  FPDFBitmap_BGRx = 3;
  FPDFBitmap_BGRA = 4;

  // Find text
  FPDF_MATCHCASE = $00000001;
  FPDF_MATCHWHOLEWORD = $00000002;

  // Interactive form type, field type and field flags
  FORMTYPE_NONE = 0;
  FORMTYPE_ACRO_FORM = 1;
  FORMTYPE_XFA_FULL = 2;
  FORMTYPE_XFA_FOREGROUND = 3;
  FPDF_FORMFIELD_UNKNOWN = 0;
  FPDF_FORMFIELD_PUSHBUTTON = 1;
  FPDF_FORMFIELD_CHECKBOX = 2;
  FPDF_FORMFIELD_RADIOBUTTON = 3;
  FPDF_FORMFIELD_COMBOBOX = 4;
  FPDF_FORMFIELD_LISTBOX = 5;
  FPDF_FORMFIELD_TEXTFIELD = 6;
  FPDF_FORMFIELD_SIGNATURE = 7;
  FPDF_FORMFLAG_NONE = 0;
  FPDF_FORMFLAG_READONLY = 1;
  FPDF_FORMFLAG_REQUIRED = 2;
  FPDF_FORMFLAG_NOEXPORT = 4;
  FPDF_FORMFLAG_TEXT_MULTILINE = 1 shl 12;
  FPDF_FORMFLAG_TEXT_PASSWORD = 1 shl 13;
  FPDF_FORMFLAG_CHOICE_COMBO = 1 shl 17;
  FPDF_FORMFLAG_CHOICE_EDIT = 1 shl 18;
  FPDF_FORMFLAG_CHOICE_MULTI_SELECT = 1 shl 21;

  // Flags for FPDF_SaveAsCopy / FPDF_SaveWithVersion (fpdf_save.h)
  FPDF_INCREMENTAL = 1;
  FPDF_NO_INCREMENTAL = 2;
  FPDF_REMOVE_SECURITY = 3;

type
  // Opaque types (pointers to internal PDFium structures)
  FPDF_DOCUMENT = type Pointer;
  FPDF_PAGE = type Pointer;
  FPDF_BITMAP = type Pointer;
  FPDF_TEXTPAGE = type Pointer;
  FPDF_PAGELINK = type Pointer;
  FPDF_SCHHANDLE = type Pointer;
  FPDF_BOOKMARK = type Pointer;
  FPDF_DEST = type Pointer;
  FPDF_ACTION = type Pointer;
  FPDF_LINK = type Pointer;
  FPDF_FORMHANDLE = type Pointer;
  FPDF_ANNOTATION = type Pointer;

  // Basic types
  FPDF_BOOL = type Integer;
  // FPDF_DWORD mirrors C 'unsigned long': 32-bit on Windows (LLP64) and on
  // 32-bit POSIX, 64-bit on 64-bit POSIX (LP64). Do NOT use this for fields
  // declared 'unsigned int' (e.g. V8EmbedderSlot) or 'int' (e.g. the size
  // argument to FPDF_LoadMemDocument) - those are always 32-bit.
  {$IFDEF MSWINDOWS}
  FPDF_DWORD = type Cardinal; // Always 32-bit on Windows (LLP64)
  {$ELSE}
    {$IFDEF CPU64BITS}
  FPDF_DWORD = type UInt64;   // 64-bit on 64-bit POSIX (LP64)
    {$ELSE}
  FPDF_DWORD = type Cardinal; // 32-bit on 32-bit POSIX
    {$ENDIF}
  {$ENDIF}
  FPDF_WCHAR = type Word;
  FPDF_BYTESTRING = type PAnsiChar;
  FPDF_WIDESTRING = type PWideChar;
  FPDF_STRING = type PAnsiChar;

  // Structures
  PFS_MATRIX = ^FS_MATRIX;
  FS_MATRIX = record
    A: Single;
    B: Single;
    C: Single;
    D: Single;
    E: Single;
    F: Single;
  end;

  PFS_RECTF = ^FS_RECTF;
  FS_RECTF = record
    Left: Single;
    Top: Single;
    Right: Single;
    Bottom: Single;
  end;

  PFS_SIZEF = ^FS_SIZEF;
  FS_SIZEF = record
    Width: Single;
    Height: Single;
  end;

  PFS_POINTF = ^FS_POINTF;
  FS_POINTF = record
    X: Single;
    Y: Single;
  end;

  PFPDF_LIBRARY_CONFIG = ^FPDF_LIBRARY_CONFIG;
  FPDF_LIBRARY_CONFIG = record
    Version: Integer;
    UserFontPaths: PPAnsiChar;
    Isolate: Pointer;
    // C 'unsigned int', always 32-bit, unlike FPDF_DWORD on 64-bit POSIX
    V8EmbedderSlot: Cardinal;
  end;

  // Callback function for custom file access
  // Returns non-zero if successful, zero for error
  TFPDFFileAccessGetBlock = function(param: Pointer; position: FPDF_DWORD;
    pBuf: PByte; size: FPDF_DWORD): Integer; cdecl;

  // Structure for custom file access (streaming support)
  PFPDF_FILEACCESS = ^FPDF_FILEACCESS;
  FPDF_FILEACCESS = record
    m_FileLen: FPDF_DWORD;      // Total file length in bytes
    m_GetBlock: TFPDFFileAccessGetBlock;  // Callback to read data blocks
    m_Param: Pointer;           // Custom user data passed to callback
  end;

  // Output sink for FPDF_SaveAsCopy (fpdf_save.h). Set Version to 1 and
  // WriteBlock; embed the record as the first field of a larger record to
  // carry your own state, PDFium passes the pointer back to WriteBlock.
  PFPDF_FILEWRITE = ^FPDF_FILEWRITE;
  FPDF_FILEWRITE = record
    Version: Integer;
    // Returns non-zero on success. Size is 'unsigned long' in C.
    WriteBlock: function(This: PFPDF_FILEWRITE; Data: Pointer; Size: FPDF_DWORD): Integer; cdecl;
  end;

  PFPDF_FORMFILLINFO = ^FPDF_FORMFILLINFO;

  TFPDFFormTimerCallback = procedure(Id: Integer); cdecl;

  FPDF_SYSTEMTIME = record
    Year, Month, DayOfWeek, Day, Hour, Minute, Second, Milliseconds: Word;
  end;

  // Version 1 layout (fpdf_formfill.h). Keep the record alive until
  // FPDFDOC_ExitFormFillEnvironment and set Version to 1.
  FPDF_FORMFILLINFO = record
    Version: Integer;
    Release: procedure(Info: PFPDF_FORMFILLINFO); cdecl;
    Invalidate: procedure(Info: PFPDF_FORMFILLINFO; Page: FPDF_PAGE; Left, Top, Right, Bottom: Double); cdecl;
    OutputSelectedRect: procedure(Info: PFPDF_FORMFILLINFO; Page: FPDF_PAGE; Left, Top, Right, Bottom: Double); cdecl;
    SetCursor: procedure(Info: PFPDF_FORMFILLINFO; CursorType: Integer); cdecl;
    SetTimer: function(Info: PFPDF_FORMFILLINFO; Elapse: Integer; Callback: TFPDFFormTimerCallback): Integer; cdecl;
    KillTimer: procedure(Info: PFPDF_FORMFILLINFO; TimerId: Integer); cdecl;
    GetLocalTime: function(Info: PFPDF_FORMFILLINFO): FPDF_SYSTEMTIME; cdecl;
    OnChange: procedure(Info: PFPDF_FORMFILLINFO); cdecl;
    GetPage: function(Info: PFPDF_FORMFILLINFO; Document: FPDF_DOCUMENT; PageIndex: Integer): FPDF_PAGE; cdecl;
    GetCurrentPage: function(Info: PFPDF_FORMFILLINFO; Document: FPDF_DOCUMENT): FPDF_PAGE; cdecl;
    GetRotation: function(Info: PFPDF_FORMFILLINFO; Page: FPDF_PAGE): Integer; cdecl;
    ExecuteNamedAction: procedure(Info: PFPDF_FORMFILLINFO; Action: FPDF_BYTESTRING); cdecl;
    SetTextFieldFocus: procedure(Info: PFPDF_FORMFILLINFO; Value: FPDF_WIDESTRING; ValueLength: FPDF_DWORD; IsFocus: FPDF_BOOL); cdecl;
    DoURIAction: procedure(Info: PFPDF_FORMFILLINFO; URI: FPDF_BYTESTRING); cdecl;
    DoGoToAction: procedure(Info: PFPDF_FORMFILLINFO; PageIndex, ZoomMode: Integer; Positions: PSingle; PositionCount: Integer); cdecl;
    JavaScriptPlatform: Pointer;
  end;

// On Windows all imports are delay loaded, so the application can decide
// which pdfium.dll gets loaded (e.g. via SetDllDirectory or LoadLibrary)
// before the first PDFium call. "delayed" is Windows specific (W1002).
{$WARN SYMBOL_PLATFORM OFF}

// Library initialization and cleanup
procedure FPDF_InitLibrary; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
procedure FPDF_InitLibraryWithConfig(const AConfig: PFPDF_LIBRARY_CONFIG); cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
procedure FPDF_DestroyLibrary; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};

// Error handling
function FPDF_GetLastError: FPDF_DWORD; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};

// Document functions
function FPDF_LoadDocument(const AFilePath: FPDF_STRING; const APassword: FPDF_BYTESTRING): FPDF_DOCUMENT; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
function FPDF_LoadMemDocument(const ADataBuf: Pointer; ASize: Integer; const APassword: FPDF_BYTESTRING): FPDF_DOCUMENT; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
function FPDF_LoadCustomDocument(pFileAccess: PFPDF_FILEACCESS; const APassword: FPDF_BYTESTRING): FPDF_DOCUMENT; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
procedure FPDF_CloseDocument(ADocument: FPDF_DOCUMENT); cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
function FPDF_GetPageCount(ADocument: FPDF_DOCUMENT): Integer; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
function FPDF_GetFileVersion(ADocument: FPDF_DOCUMENT; var AFileVersion: Integer): FPDF_BOOL; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
function FPDF_GetPageSizeByIndex(ADocument: FPDF_DOCUMENT; APageIndex: Integer; out AWidth: Double; out AHeight: Double): FPDF_BOOL; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
function FPDF_GetMetaText(ADocument: FPDF_DOCUMENT; const ATag: FPDF_BYTESTRING; ABuffer: Pointer; ABufLen: FPDF_DWORD): FPDF_DWORD; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};

// Page functions (fpdfview.h)
function FPDF_LoadPage(ADocument: FPDF_DOCUMENT; APageIndex: Integer): FPDF_PAGE; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
procedure FPDF_ClosePage(APage: FPDF_PAGE); cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
function FPDF_GetPageWidth(APage: FPDF_PAGE): Double; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
function FPDF_GetPageHeight(APage: FPDF_PAGE): Double; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};

// Page edit functions (fpdf_edit.h)
function FPDFPage_GetRotation(APage: FPDF_PAGE): Integer; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};

// Bitmap functions
function FPDFBitmap_Create(AWidth: Integer; AHeight: Integer; AAlpha: Integer): FPDF_BITMAP; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
function FPDFBitmap_CreateEx(AWidth: Integer; AHeight: Integer; AFormat: Integer; AFirstScan: Pointer; AStride: Integer): FPDF_BITMAP; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
procedure FPDFBitmap_Destroy(ABitmap: FPDF_BITMAP); cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
function FPDFBitmap_GetBuffer(ABitmap: FPDF_BITMAP): Pointer; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
function FPDFBitmap_GetWidth(ABitmap: FPDF_BITMAP): Integer; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
function FPDFBitmap_GetHeight(ABitmap: FPDF_BITMAP): Integer; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
function FPDFBitmap_GetStride(ABitmap: FPDF_BITMAP): Integer; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
procedure FPDFBitmap_FillRect(ABitmap: FPDF_BITMAP; ALeft: Integer; ATop: Integer; AWidth: Integer; AHeight: Integer; AColor: FPDF_DWORD); cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};

// Rendering functions
procedure FPDF_RenderPageBitmap(ABitmap: FPDF_BITMAP; APage: FPDF_PAGE; AStartX: Integer; AStartY: Integer; ASizeX: Integer; ASizeY: Integer; ARotate: Integer; AFlags: Integer); cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};

// Coordinate conversion (fpdfview.h).
// FPDF_CALLCONV is empty for consumers (stdcall only when PDFium itself is
// built with FPDFSDK_EXPORTS), so these follow the unit's cdecl binding.
// Signatures verified against public/fpdfview.h:
//   FPDF_BOOL FPDF_DeviceToPage(FPDF_PAGE page, int start_x, int start_y,
//       int size_x, int size_y, int rotate, int device_x, int device_y,
//       double* page_x, double* page_y);
//   FPDF_BOOL FPDF_PageToDevice(FPDF_PAGE page, int start_x, int start_y,
//       int size_x, int size_y, int rotate, double page_x, double page_y,
//       int* device_x, int* device_y);
// start_*/size_* must match the values passed to FPDF_RenderPageBitmap.
// Page space is bottom-up (origin at the left-bottom of the page).
function FPDF_DeviceToPage(APage: FPDF_PAGE; AStartX, AStartY, ASizeX, ASizeY, ARotate: Integer;
  ADeviceX, ADeviceY: Integer; out APageX, APageY: Double): FPDF_BOOL; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
function FPDF_PageToDevice(APage: FPDF_PAGE; AStartX, AStartY, ASizeX, ASizeY, ARotate: Integer;
  APageX, APageY: Double; out ADeviceX, ADeviceY: Integer): FPDF_BOOL; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};

{$IFDEF MSWINDOWS}
procedure FPDF_RenderPage(ADC: HDC; APage: FPDF_PAGE; AStartX: Integer; AStartY: Integer; ASizeX: Integer; ASizeY: Integer; ARotate: Integer; AFlags: Integer); cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
{$ENDIF}

// Text functions
function FPDFText_LoadPage(APage: FPDF_PAGE): FPDF_TEXTPAGE; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
procedure FPDFText_ClosePage(ATextPage: FPDF_TEXTPAGE); cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
function FPDFText_CountChars(ATextPage: FPDF_TEXTPAGE): Integer; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
function FPDFText_GetUnicode(ATextPage: FPDF_TEXTPAGE; AIndex: Integer): Cardinal; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
function FPDFText_GetText(ATextPage: FPDF_TEXTPAGE; AStartIndex: Integer; ACount: Integer; AResult: PWideChar): Integer; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};

function FPDFText_GetCharBox(ATextPage: FPDF_TEXTPAGE; AIndex: Integer; var ALeft, ARight, ABottom, ATop: Double): Boolean; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
function FPDFText_GetCharIndexAtPos(ATextPage: FPDF_TEXTPAGE; AX, AY, AXTolerance, AYTolerance: Double): Integer; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
function FPDFText_GetRect(ATextPage: FPDF_TEXTPAGE; AIndex: Integer; var ALeft, ATop, ARight, ABottom: Double): Boolean; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};

function FPDFText_FindStart(ATextPage: FPDF_TEXTPAGE; AFindwhat: PWideChar; AFlags: FPDF_DWORD; AStartIndex: Integer): FPDF_SCHHANDLE; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
function FPDFText_FindNext(ASchHandle: FPDF_SCHHANDLE): Boolean; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
function FPDFText_FindPrev(ASchHandle: FPDF_SCHHANDLE): Boolean; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
function FPDFText_GetSchResultIndex(ASchHandle: FPDF_SCHHANDLE): Integer; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
function FPDFText_GetSchCount(ASchHandle: FPDF_SCHHANDLE): Integer; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
procedure FPDFText_FindClose(ASchHandle: FPDF_SCHHANDLE); cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};

function FPDFText_CountRects(ATextPage: FPDF_TEXTPAGE; AStartIndex, ACount: Integer): Integer; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
function FPDFText_GetBoundedText(ATextPage: FPDF_TEXTPAGE; ALeft, ATop, ARight, ABottom: Double; ABuffer: PWideChar; ABufLen: Integer): Integer; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};

// Bookmark functions
function FPDFBookmark_GetFirstChild(ADocument: FPDF_DOCUMENT; ABookmark: FPDF_BOOKMARK): FPDF_BOOKMARK; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
function FPDFBookmark_GetNextSibling(ADocument: FPDF_DOCUMENT; ABookmark: FPDF_BOOKMARK): FPDF_BOOKMARK; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
function FPDFBookmark_GetTitle(ABookmark: FPDF_BOOKMARK; ABuffer: Pointer; ABufLen: FPDF_DWORD): FPDF_DWORD; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
function FPDFBookmark_GetDest(ADocument: FPDF_DOCUMENT; ABookmark: FPDF_BOOKMARK): FPDF_DEST; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};

// Form filling (fpdf_formfill.h)
function FPDF_GetFormType(Document: FPDF_DOCUMENT): Integer; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
function FPDFDOC_InitFormFillEnvironment(Document: FPDF_DOCUMENT; Info: PFPDF_FORMFILLINFO): FPDF_FORMHANDLE; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
procedure FPDFDOC_ExitFormFillEnvironment(Form: FPDF_FORMHANDLE); cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
procedure FORM_OnAfterLoadPage(Page: FPDF_PAGE; Form: FPDF_FORMHANDLE); cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
procedure FORM_OnBeforeClosePage(Page: FPDF_PAGE; Form: FPDF_FORMHANDLE); cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
function FORM_SetFocusedAnnot(Form: FPDF_FORMHANDLE; Annotation: FPDF_ANNOTATION): FPDF_BOOL; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
function FORM_SelectAllText(Form: FPDF_FORMHANDLE; Page: FPDF_PAGE): FPDF_BOOL; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
procedure FORM_ReplaceSelection(Form: FPDF_FORMHANDLE; Page: FPDF_PAGE; Text: FPDF_WIDESTRING); cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
function FORM_ForceToKillFocus(Form: FPDF_FORMHANDLE): FPDF_BOOL; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
function FORM_OnFocus(Form: FPDF_FORMHANDLE; Page: FPDF_PAGE; Modifier: Integer; PageX, PageY: Double): FPDF_BOOL; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
function FORM_OnLButtonDown(Form: FPDF_FORMHANDLE; Page: FPDF_PAGE; Modifier: Integer; PageX, PageY: Double): FPDF_BOOL; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
function FORM_OnLButtonUp(Form: FPDF_FORMHANDLE; Page: FPDF_PAGE; Modifier: Integer; PageX, PageY: Double): FPDF_BOOL; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
function FORM_SetIndexSelected(Form: FPDF_FORMHANDLE; Page: FPDF_PAGE; Index: Integer; Selected: FPDF_BOOL): FPDF_BOOL; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
function FORM_IsIndexSelected(Form: FPDF_FORMHANDLE; Page: FPDF_PAGE; Index: Integer): FPDF_BOOL; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
procedure FPDF_FFLDraw(Form: FPDF_FORMHANDLE; Bitmap: FPDF_BITMAP; Page: FPDF_PAGE; X, Y, Width, Height, Rotation, Flags: Integer); cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};

// Saving (fpdf_save.h)
function FPDF_SaveAsCopy(Document: FPDF_DOCUMENT; FileWrite: PFPDF_FILEWRITE; Flags: FPDF_DWORD): FPDF_BOOL; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
function FPDF_SaveWithVersion(Document: FPDF_DOCUMENT; FileWrite: PFPDF_FILEWRITE; Flags: FPDF_DWORD; FileVersion: Integer): FPDF_BOOL; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};

// Annotations and form fields (fpdf_annot.h)
function FPDFPage_GetAnnotCount(Page: FPDF_PAGE): Integer; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
function FPDFPage_GetAnnot(Page: FPDF_PAGE; Index: Integer): FPDF_ANNOTATION; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
procedure FPDFPage_CloseAnnot(Annotation: FPDF_ANNOTATION); cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
function FPDFAnnot_GetFormFieldType(Form: FPDF_FORMHANDLE; Annotation: FPDF_ANNOTATION): Integer; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
function FPDFAnnot_GetFormFieldFlags(Form: FPDF_FORMHANDLE; Annotation: FPDF_ANNOTATION): Integer; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
function FPDFAnnot_GetFormFieldName(Form: FPDF_FORMHANDLE; Annotation: FPDF_ANNOTATION; Buffer: PWideChar; BufferBytes: FPDF_DWORD): FPDF_DWORD; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
function FPDFAnnot_GetFormFieldValue(Form: FPDF_FORMHANDLE; Annotation: FPDF_ANNOTATION; Buffer: PWideChar; BufferBytes: FPDF_DWORD): FPDF_DWORD; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
function FPDFAnnot_IsChecked(Form: FPDF_FORMHANDLE; Annotation: FPDF_ANNOTATION): FPDF_BOOL; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
// -1 when the field has no option list
function FPDFAnnot_GetOptionCount(Form: FPDF_FORMHANDLE; Annotation: FPDF_ANNOTATION): Integer; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
function FPDFAnnot_GetOptionLabel(Form: FPDF_FORMHANDLE; Annotation: FPDF_ANNOTATION; Index: Integer; Buffer: PWideChar; BufferBytes: FPDF_DWORD): FPDF_DWORD; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
function FPDFAnnot_IsOptionSelected(Form: FPDF_FORMHANDLE; Annotation: FPDF_ANNOTATION; Index: Integer): FPDF_BOOL; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};
// Rect in page coordinates; top holds the larger y value
function FPDFAnnot_GetRect(Annotation: FPDF_ANNOTATION; Rect: PFS_RECTF): FPDF_BOOL; cdecl; external PDFIUM_DLL {$IFDEF MSWINDOWS}delayed{$ENDIF};

{$WARN SYMBOL_PLATFORM DEFAULT}

// Helper functions
function FPDF_BoolToBoolean(AValue: FPDF_BOOL): Boolean; inline;
function BooleanToFPDF_Bool(AValue: Boolean): FPDF_BOOL; inline;
function FPDF_ErrorToString(AError: FPDF_DWORD): string;

implementation

function FPDF_BoolToBoolean(AValue: FPDF_BOOL): Boolean;
begin
  Result := AValue <> 0;
end;

function BooleanToFPDF_Bool(AValue: Boolean): FPDF_BOOL;
begin
  if AValue then
    Result := 1
  else
    Result := 0;
end;

function FPDF_ErrorToString(AError: FPDF_DWORD): string;
begin
  case AError of
    FPDF_ERR_SUCCESS: Result := 'Success';
    FPDF_ERR_UNKNOWN: Result := 'Unknown error';
    FPDF_ERR_FILE: Result := 'File not found or could not be opened';
    FPDF_ERR_FORMAT: Result := 'File not in PDF format or corrupted';
    FPDF_ERR_PASSWORD: Result := 'Password required or incorrect password';
    FPDF_ERR_SECURITY: Result := 'Unsupported security scheme';
    FPDF_ERR_PAGE: Result := 'Page not found or content error';
  else
    Result := Format('Unknown error code: %u', [AError]);
  end;
end;

end.

