{*******************************************************************************
  Unit: DX.Pdf.FormSave.Tests

  Part of DX Pdfium4D - Delphi Cross-Platform Wrapper für Pdfium
  https://github.com/omonien/DX-Pdfium4D

  Description:
    Tests for saving documents with filled forms (TPdfDocument.SaveToStream,
    SaveToFile) and for the repaint request of the viewer core when a form
    field changes (TPdfViewerCore listens to TPdfForm.OnInvalidate).

  Author: Olaf Monien
  Copyright (c) 2026 Olaf Monien
  License: MIT - see LICENSE file
*******************************************************************************}
unit DX.Pdf.FormSave.Tests;

interface

uses
  DUnitX.TestFramework,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.IOUtils,
  DX.Pdf.API,
  DX.Pdf.Document,
  DX.Pdf.Viewer.Core,
  DX.Pdf.FormTestSupport;

{$M+}

type
  // Counts render requests instead of drawing; with HoldRender a render stays "running"
  // until FinishRender is called
  TTestViewerCore = class(TPdfViewerCore)
  strict protected
    procedure DoRenderCurrentPage; override;
    procedure DoShowLoadingIndicator(AShow: Boolean); override;
  public
    RenderCount: Integer;
    HoldRender: Boolean;
    procedure FinishRender;
  end;

  // A stream that refuses to take data
  TFailingStream = class(TStream)
  public
    function Read(var Buffer; Count: Longint): Longint; override;
    function Write(const Buffer; Count: Longint): Longint; override;
    function Seek(const Offset: Int64; Origin: TSeekOrigin): Int64; override;
  end;

  TSaveTestDocument = class(TPdfDocument)
  strict protected
    function SaveWithFlags(AStream: TStream; AMode: TPdfSaveMode;
      AFileVersion: Integer): Boolean; override;
  public
    FailAfterWrite: Boolean;
  end;

  [TestFixture]
  TPdfFormSaveTests = class
  private
    FDocument: TSaveTestDocument;
    FReloaded: TPdfDocument;
    FSaved: TBytesStream;
    FTempDir: string;
    FTempFile: string;
    procedure LoadWidgets;
    procedure Reload;
  public
    [Setup]
    procedure Setup;
    [TearDown]
    procedure TearDown;

    [Test]
    procedure TestSaveTextFieldRoundTrip;
    [Test]
    procedure TestSaveUnicodeTextRoundTrip;
    [Test]
    procedure TestSaveWidgetsRoundTrip;
    [Test]
    procedure TestSaveIncrementalKeepsOriginalBytes;
    [Test]
    procedure TestSaveIncrementalRoundTrip;
    [Test]
    procedure TestSaveFullRewriteRoundTrip;
    [Test]
    procedure TestSaveRemoveSecurityRoundTrip;
    [Test]
    procedure TestSaveWithFileVersion;
    [Test]
    procedure TestSaveDocumentWithoutForm;
    [Test]
    procedure TestSaveToFileRoundTrip;
    [Test]
    procedure TestSaveToFileReplacesExistingCopy;
    [Test]
    procedure TestSaveToFileWriteFailurePreservesExistingCopy;
    [Test]
    procedure TestSaveToFileOverSourceRaises;
    [Test]
    procedure TestSaveWithoutDocumentRaises;
    [Test]
    procedure TestSaveToFailingStreamRaises;
    [Test]
    procedure TestSaveToFailingFileLeavesNothing;
  end;

  [TestFixture]
  TPdfFormViewerCoreTests = class
  private
    FCore: TTestViewerCore;
    FUserInvalidateCount: Integer;
    procedure HandleUserInvalidate(ASender: TObject; APage: TPdfPage; const ARect: TRectF);
  public
    [Setup]
    procedure Setup;
    [TearDown]
    procedure TearDown;

    [Test]
    procedure TestFieldChangeRequestsRender;
    [Test]
    procedure TestUserHandlerStillCalled;
    [Test]
    procedure TestChangesAreCoalesced;
    [Test]
    procedure TestChangeDuringRenderWaitsForRenderEnd;
    [Test]
    procedure TestNoRenderWhenFormRenderingIsOff;
    [Test]
    procedure TestNoRenderForDocumentWithoutForm;
  end;

implementation

{ TTestViewerCore }

procedure TTestViewerCore.DoRenderCurrentPage;
begin
  Inc(RenderCount);
  if not HoldRender then
    IsRendering := False;
end;

procedure TTestViewerCore.DoShowLoadingIndicator(AShow: Boolean);
begin
end;

procedure TTestViewerCore.FinishRender;
begin
  IsRendering := False;
end;

{ TFailingStream }

function TFailingStream.Read(var Buffer; Count: Longint): Longint;
begin
  Result := 0;
end;

function TFailingStream.Write(const Buffer; Count: Longint): Longint;
begin
  raise EWriteError.Create('Disk full');
end;

function TFailingStream.Seek(const Offset: Int64; Origin: TSeekOrigin): Int64;
begin
  Result := 0;
end;

{ TSaveTestDocument }

function TSaveTestDocument.SaveWithFlags(AStream: TStream; AMode: TPdfSaveMode;
  AFileVersion: Integer): Boolean;
var
  LByte: Byte;
begin
  if not FailAfterWrite then
    Exit(inherited SaveWithFlags(AStream, AMode, AFileVersion));
  // Write to the actual save stream before simulating a serialization failure.
  LByte := $25;
  AStream.WriteBuffer(LByte, SizeOf(LByte));
  Result := False;
end;

{ TPdfFormSaveTests }

procedure TPdfFormSaveTests.Setup;
begin
  FDocument := TSaveTestDocument.Create;
  FReloaded := TPdfDocument.Create;
  FSaved := TBytesStream.Create;
  FTempDir := TPath.Combine(TPath.GetTempPath, 'dx-pdf-save-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FTempDir);
  FTempFile := TPath.Combine(FTempDir, 'copy.pdf');
end;

procedure TPdfFormSaveTests.TearDown;
begin
  FreeAndNil(FReloaded);
  FreeAndNil(FDocument);
  FreeAndNil(FSaved);
  if TDirectory.Exists(FTempDir) then
    TDirectory.Delete(FTempDir, True);
end;

procedure TPdfFormSaveTests.LoadWidgets;
begin
  FDocument.LoadFromStream(TBytesStream.Create(CreateWidgetsPdfBytes), True);
end;

// Opens what was written to FSaved in FReloaded
procedure TPdfFormSaveTests.Reload;
begin
  FSaved.Position := 0;
  FReloaded.LoadFromStream(TBytesStream.Create(Copy(FSaved.Bytes, 0, FSaved.Size)), True);
end;

procedure TPdfFormSaveTests.TestSaveTextFieldRoundTrip;
begin
  FDocument.LoadFromStream(TBytesStream.Create(CreateAcroFormPdfBytes), True);
  FDocument.Pages[0].FormFields[CEditableFieldIndex].Value := 'Saved';
  FDocument.SaveToStream(FSaved);
  Assert.IsTrue(FSaved.Size > 0, 'Nothing written');
  Reload;
  Assert.AreEqual(Ord(pftAcroForm), Ord(FReloaded.FormType));
  Assert.AreEqual('Saved', FReloaded.Pages[0].FormFields[CEditableFieldIndex].Value);
  // The untouched field keeps its value
  Assert.AreEqual(CReadOnlyFieldValue, FReloaded.Pages[0].FormFields[CReadOnlyFieldIndex].Value);
end;

procedure TPdfFormSaveTests.TestSaveUnicodeTextRoundTrip;
const
  CText = 'Gr'#$00FC#$00DF'e '#$00E4#$00F6#$00FC;
begin
  FDocument.LoadFromStream(TBytesStream.Create(CreateAcroFormPdfBytes), True);
  FDocument.Pages[0].FormFields[CEditableFieldIndex].Value := CText;
  FDocument.SaveToStream(FSaved);
  Reload;
  Assert.AreEqual(CText, FReloaded.Pages[0].FormFields[CEditableFieldIndex].Value);
end;

procedure TPdfFormSaveTests.TestSaveWidgetsRoundTrip;
var
  LPage: TPdfPage;
begin
  LoadWidgets;
  LPage := FDocument.Pages[0];
  LPage.FormFields[CCheckBoxIndex].Checked := True;
  LPage.FormFields[CRadioAIndex].Checked := True;
  LPage.FormFields[CComboIndex].SelectedIndex := 2;
  LPage.FormFields[CEditComboIndex].Value := 'Typed';
  LPage.FormFields[CListIndex].SelectedIndex := 0;
  LPage.FormFields[CMultiListIndex].SetOptionSelected(1, True);
  FDocument.SaveToStream(FSaved);
  Reload;
  LPage := FReloaded.Pages[0];
  Assert.IsTrue(LPage.FormFields[CCheckBoxIndex].Checked, 'check box');
  Assert.IsTrue(LPage.FormFields[CFixedCheckBoxIndex].Checked, 'fixed check box');
  Assert.IsTrue(LPage.FormFields[CRadioAIndex].Checked, 'radio A');
  Assert.IsFalse(LPage.FormFields[CRadioBIndex].Checked, 'radio B');
  Assert.AreEqual(2, LPage.FormFields[CComboIndex].SelectedIndex, 'combo');
  Assert.AreEqual('Typed', LPage.FormFields[CEditComboIndex].Value, 'editable combo');
  Assert.AreEqual(0, LPage.FormFields[CListIndex].SelectedIndex, 'list');
  Assert.IsTrue(LPage.FormFields[CMultiListIndex].IsOptionSelected(0), 'tags 0');
  Assert.IsTrue(LPage.FormFields[CMultiListIndex].IsOptionSelected(1), 'tags 1');
  Assert.IsTrue(LPage.FormFields[CMultiListIndex].IsOptionSelected(2), 'tags 2');
end;

procedure TPdfFormSaveTests.TestSaveIncrementalKeepsOriginalBytes;
var
  LOriginal: TBytes;
  LSaved: TBytes;
begin
  LOriginal := CreateAcroFormPdfBytes;
  FDocument.LoadFromStream(TBytesStream.Create(LOriginal), True);
  FDocument.Pages[0].FormFields[CEditableFieldIndex].Value := 'Appended';
  FDocument.SaveToStream(FSaved, psmIncremental);
  LSaved := Copy(FSaved.Bytes, 0, FSaved.Size);
  Assert.IsTrue(Length(LSaved) > Length(LOriginal), 'Changes should be appended');
  Assert.IsTrue(CompareMem(@LOriginal[0], @LSaved[0], Length(LOriginal)),
    'The original bytes should stay untouched');
end;

procedure TPdfFormSaveTests.TestSaveIncrementalRoundTrip;
begin
  FDocument.LoadFromStream(TBytesStream.Create(CreateAcroFormPdfBytes), True);
  FDocument.Pages[0].FormFields[CEditableFieldIndex].Value := 'Appended';
  FDocument.SaveToStream(FSaved, psmIncremental);
  Reload;
  Assert.AreEqual('Appended', FReloaded.Pages[0].FormFields[CEditableFieldIndex].Value);
end;

procedure TPdfFormSaveTests.TestSaveFullRewriteRoundTrip;
begin
  FDocument.LoadFromStream(TBytesStream.Create(CreateAcroFormPdfBytes), True);
  FDocument.Pages[0].FormFields[CEditableFieldIndex].Value := 'Rewritten';
  FDocument.SaveToStream(FSaved, psmFullRewrite);
  Reload;
  Assert.AreEqual('Rewritten', FReloaded.Pages[0].FormFields[CEditableFieldIndex].Value);
end;

procedure TPdfFormSaveTests.TestSaveRemoveSecurityRoundTrip;
begin
  FDocument.LoadFromStream(TBytesStream.Create(CreateAcroFormPdfBytes), True);
  FDocument.Pages[0].FormFields[CEditableFieldIndex].Value := 'Open';
  FDocument.SaveToStream(FSaved, psmRemoveSecurity);
  Reload;
  Assert.AreEqual('Open', FReloaded.Pages[0].FormFields[CEditableFieldIndex].Value);
end;

procedure TPdfFormSaveTests.TestSaveWithFileVersion;
var
  LHeader: string;
begin
  FDocument.LoadFromStream(TBytesStream.Create(CreateAcroFormPdfBytes), True);
  FDocument.SaveToStream(FSaved, psmFullRewrite, 15);
  LHeader := TEncoding.ASCII.GetString(FSaved.Bytes, 0, 8);
  Assert.AreEqual('%PDF-1.5', LHeader);
end;

procedure TPdfFormSaveTests.TestSaveDocumentWithoutForm;
begin
  FDocument.LoadFromStream(TBytesStream.Create(CreateNoFormPdfBytes), True);
  FDocument.SaveToStream(FSaved);
  Reload;
  Assert.AreEqual(1, FReloaded.PageCount);
  Assert.AreEqual(Ord(pftNone), Ord(FReloaded.FormType));
end;

procedure TPdfFormSaveTests.TestSaveToFileRoundTrip;
begin
  FDocument.LoadFromStream(TBytesStream.Create(CreateAcroFormPdfBytes), True);
  FDocument.Pages[0].FormFields[CEditableFieldIndex].Value := 'On disk';
  FDocument.SaveToFile(FTempFile);
  Assert.IsTrue(TFile.Exists(FTempFile), 'File missing');
  FReloaded.LoadFromFile(FTempFile);
  Assert.AreEqual('On disk', FReloaded.Pages[0].FormFields[CEditableFieldIndex].Value);
  // Saving a document that was loaded from a file works to another file
  FReloaded.Pages[0].FormFields[CEditableFieldIndex].Value := 'Second';
  FSaved.Clear;
  FReloaded.SaveToStream(FSaved);
  Assert.IsTrue(FSaved.Size > 0);
end;

procedure TPdfFormSaveTests.TestSaveToFileReplacesExistingCopy;
begin
  FDocument.LoadFromStream(TBytesStream.Create(CreateAcroFormPdfBytes), True);
  FDocument.Pages[0].FormFields[CEditableFieldIndex].Value := 'First save';
  FDocument.SaveToFile(FTempFile);
  FDocument.Pages[0].FormFields[CEditableFieldIndex].Value := 'Replacement';
  FDocument.SaveToFile(FTempFile);

  FReloaded.LoadFromFile(FTempFile);
  Assert.AreEqual('Replacement', FReloaded.Pages[0].FormFields[CEditableFieldIndex].Value);
  Assert.AreEqual(1, Length(TDirectory.GetFiles(FTempDir)), 'No temporary file expected');
end;

procedure TPdfFormSaveTests.TestSaveToFileWriteFailurePreservesExistingCopy;
var
  LBefore: TBytes;
  LAfter: TBytes;
begin
  FDocument.LoadFromStream(TBytesStream.Create(CreateAcroFormPdfBytes), True);
  FDocument.Pages[0].FormFields[CEditableFieldIndex].Value := 'Last good copy';
  FDocument.SaveToFile(FTempFile);
  LBefore := TFile.ReadAllBytes(FTempFile);
  FDocument.Pages[0].FormFields[CEditableFieldIndex].Value := 'Only in memory';
  FDocument.FailAfterWrite := True;

  Assert.WillRaise(
    procedure
    begin
      FDocument.SaveToFile(FTempFile);
    end, EPdfSaveException);
  Assert.IsTrue(TFile.Exists(FTempFile), 'The previous copy must still exist');
  LAfter := TFile.ReadAllBytes(FTempFile);
  Assert.AreEqual(Length(LBefore), Length(LAfter));
  Assert.IsTrue(CompareMem(Pointer(LBefore), Pointer(LAfter), Length(LBefore)),
    'The previous copy must be unchanged');
  Assert.AreEqual(1, Length(TDirectory.GetFiles(FTempDir)), 'No temporary file expected');
end;

procedure TPdfFormSaveTests.TestSaveToFileOverSourceRaises;
begin
  TFile.WriteAllBytes(FTempFile, CreateAcroFormPdfBytes);
  FDocument.LoadFromFile(FTempFile);
  Assert.WillRaise(
    procedure
    begin
      FDocument.SaveToFile(FTempFile);
    end, EPdfSaveException);
  // The source file is still a valid document
  FReloaded.LoadFromStream(TBytesStream.Create(TFile.ReadAllBytes(FTempFile)), True);
  Assert.AreEqual(CEditableFieldValue, FReloaded.Pages[0].FormFields[CEditableFieldIndex].Value);
end;

procedure TPdfFormSaveTests.TestSaveWithoutDocumentRaises;
begin
  Assert.WillRaise(
    procedure
    begin
      FDocument.SaveToStream(FSaved);
    end, EPdfSaveException);
  Assert.WillRaise(
    procedure
    begin
      FDocument.SaveToFile(FTempFile);
    end, EPdfSaveException);
end;

procedure TPdfFormSaveTests.TestSaveToFailingStreamRaises;
var
  LStream: TFailingStream;
begin
  FDocument.LoadFromStream(TBytesStream.Create(CreateAcroFormPdfBytes), True);
  LStream := TFailingStream.Create;
  try
    Assert.WillRaise(
      procedure
      begin
        FDocument.SaveToStream(LStream);
      end, EPdfSaveException);
  finally
    LStream.Free;
  end;
end;

procedure TPdfFormSaveTests.TestSaveToFailingFileLeavesNothing;
var
  LMissingFolder: string;
begin
  FDocument.LoadFromStream(TBytesStream.Create(CreateAcroFormPdfBytes), True);
  LMissingFolder := TPath.Combine(TPath.Combine(TPath.GetTempPath, 'dx-pdf-missing-' + TGUID.NewGuid.ToString), 'x.pdf');
  Assert.WillRaise(
    procedure
    begin
      FDocument.SaveToFile(LMissingFolder);
    end);
  Assert.IsFalse(TFile.Exists(LMissingFolder), 'No file expected');
end;

{ TPdfFormViewerCoreTests }

procedure TPdfFormViewerCoreTests.Setup;
begin
  FCore := TTestViewerCore.Create(nil);
  FUserInvalidateCount := 0;
end;

procedure TPdfFormViewerCoreTests.TearDown;
begin
  // Queued repaint requests must not outlive the core
  FreeAndNil(FCore);
  CheckSynchronize;
end;

procedure TPdfFormViewerCoreTests.HandleUserInvalidate(ASender: TObject; APage: TPdfPage;
  const ARect: TRectF);
begin
  Inc(FUserInvalidateCount);
end;

procedure TPdfFormViewerCoreTests.TestFieldChangeRequestsRender;
begin
  FCore.LoadFromStream(TBytesStream.Create(CreateAcroFormPdfBytes), True);
  Assert.AreEqual(1, FCore.RenderCount, 'Loading renders once');
  FCore.Document.Pages[0].FormFields[CEditableFieldIndex].Value := 'Changed';
  // The repaint runs from the message loop, not inside the PDFium call
  Assert.AreEqual(1, FCore.RenderCount, 'Render must not start inside the callback');
  CheckSynchronize;
  Assert.AreEqual(2, FCore.RenderCount, 'Changing a field should render again');
end;

procedure TPdfFormViewerCoreTests.TestUserHandlerStillCalled;
begin
  FCore.LoadFromStream(TBytesStream.Create(CreateAcroFormPdfBytes), True);
  FCore.Document.Form.OnInvalidate := HandleUserInvalidate;
  FCore.Document.Pages[0].FormFields[CEditableFieldIndex].Value := 'Changed';
  CheckSynchronize;
  Assert.IsTrue(FUserInvalidateCount > 0, 'Application handler must still be called');
  Assert.AreEqual(2, FCore.RenderCount, 'Viewer must still render');
end;

procedure TPdfFormViewerCoreTests.TestChangesAreCoalesced;
begin
  FCore.LoadFromStream(TBytesStream.Create(CreateAcroFormPdfBytes), True);
  FCore.Document.Pages[0].FormFields[CEditableFieldIndex].Value := 'One';
  FCore.Document.Pages[0].FormFields[CEditableFieldIndex].Value := 'Two';
  FCore.Document.Pages[0].FormFields[CEditableFieldIndex].Value := 'Three';
  CheckSynchronize;
  Assert.AreEqual(2, FCore.RenderCount, 'Several changes should lead to one render');
end;

procedure TPdfFormViewerCoreTests.TestChangeDuringRenderWaitsForRenderEnd;
begin
  FCore.HoldRender := True;
  FCore.LoadFromStream(TBytesStream.Create(CreateAcroFormPdfBytes), True);
  Assert.AreEqual(1, FCore.RenderCount);
  FCore.Document.Pages[0].FormFields[CEditableFieldIndex].Value := 'Changed';
  CheckSynchronize;
  Assert.AreEqual(1, FCore.RenderCount, 'No second render while one is running');
  FCore.FinishRender;
  Assert.AreEqual(2, FCore.RenderCount, 'The change should render when the first render ends');
end;

procedure TPdfFormViewerCoreTests.TestNoRenderWhenFormRenderingIsOff;
begin
  FCore.Document.RenderFormFields := False;
  FCore.LoadFromStream(TBytesStream.Create(CreateAcroFormPdfBytes), True);
  FCore.Document.Pages[0].FormFields[CEditableFieldIndex].Value := 'Changed';
  CheckSynchronize;
  Assert.AreEqual(1, FCore.RenderCount);
end;

procedure TPdfFormViewerCoreTests.TestNoRenderForDocumentWithoutForm;
begin
  FCore.LoadFromStream(TBytesStream.Create(CreateNoFormPdfBytes), True);
  Assert.AreEqual(1, FCore.RenderCount);
  Assert.IsFalse(FCore.Document.IsFormActive, 'Rendering must not create a form for a plain document');
end;

initialization
  TDUnitX.RegisterTestFixture(TPdfFormSaveTests);
  TDUnitX.RegisterTestFixture(TPdfFormViewerCoreTests);

end.
