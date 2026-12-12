{*******************************************************************************
  Unit: DX.Pdf.FormChoice.Tests

  Part of DX Pdfium4D - Delphi Cross-Platform Wrapper für Pdfium
  https://github.com/omonien/DX-Pdfium4D

  Description:
    Tests for check boxes, radio buttons, combo boxes and list boxes of the
    form wrapper (TPdfFormField.Checked, Options, SelectedIndex,
    SetOptionSelected). The test PDF comes from CreateWidgetsPdfBytes.

  Author: Olaf Monien
  Copyright (c) 2026 Olaf Monien
  License: MIT - see LICENSE file
*******************************************************************************}
unit DX.Pdf.FormChoice.Tests;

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
  TPdfFormChoiceTests = class
  private
    FDocument: TPdfDocument;
    FInvalidateCount: Integer;
    procedure HandleInvalidate(ASender: TObject; APage: TPdfPage; const ARect: TRectF);
    function Field(AIndex: Integer): TPdfFormField;
    function RenderHash(APage: TPdfPage): Cardinal;
  public
    [Setup]
    procedure Setup;
    [TearDown]
    procedure TearDown;

    // Enumeration
    [Test]
    procedure TestWidgetTypesAndNames;

    // Check boxes
    [Test]
    procedure TestCheckBoxInitialState;
    [Test]
    procedure TestCheckBoxSetChecked;
    [Test]
    procedure TestCheckBoxSameValueIsNoOp;
    [Test]
    procedure TestCheckBoxReadOnlyRaises;
    [Test]
    procedure TestCheckedOnOtherTypeRaises;
    [Test]
    procedure TestCheckBoxFiresInvalidate;
    [Test]
    procedure TestCheckBoxChangesRendering;

    // Radio buttons
    [Test]
    procedure TestRadioInitialState;
    [Test]
    procedure TestRadioCheckUnchecksOthers;
    [Test]
    procedure TestRadioUncheckRaises;

    // Options
    [Test]
    procedure TestOptionCountAndLabels;
    [Test]
    procedure TestOptionLabelUnicode;
    [Test]
    procedure TestOptionLabelIsNotExportValue;
    [Test]
    procedure TestOptionIndexOutOfRangeRaises;
    [Test]
    procedure TestOptionsOnOtherTypeRaise;
    [Test]
    procedure TestIsMultiSelect;

    // Selection
    [Test]
    procedure TestInitialSelection;
    [Test]
    procedure TestComboSelectedIndex;
    [Test]
    procedure TestListSelectedIndex;
    [Test]
    procedure TestListClearSelection;
    [Test]
    procedure TestComboClearSelectionRaises;
    [Test]
    procedure TestSelectedIndexOutOfRangeRaises;
    [Test]
    procedure TestMultiSelectOptions;
    [Test]
    procedure TestMultiSelectSelectedIndexReplaces;

    // Text in combo boxes
    [Test]
    procedure TestEditableComboValue;
    [Test]
    procedure TestPlainComboValueRaises;
    [Test]
    procedure TestListValueRaises;
  end;

implementation

{ TPdfFormChoiceTests }

procedure TPdfFormChoiceTests.Setup;
begin
  FDocument := TPdfDocument.Create;
  FDocument.LoadFromStream(TBytesStream.Create(CreateWidgetsPdfBytes), True);
  FInvalidateCount := 0;
end;

procedure TPdfFormChoiceTests.TearDown;
begin
  FreeAndNil(FDocument);
end;

procedure TPdfFormChoiceTests.HandleInvalidate(ASender: TObject; APage: TPdfPage; const ARect: TRectF);
begin
  Inc(FInvalidateCount);
end;

function TPdfFormChoiceTests.Field(AIndex: Integer): TPdfFormField;
begin
  Result := FDocument.Pages[0].FormFields[AIndex];
end;

// Renders the page with its form fields and returns a simple checksum
function TPdfFormChoiceTests.RenderHash(APage: TPdfPage): Cardinal;
var
  LBitmap: FPDF_BITMAP;
  LY, LX: Integer;
  LRow: PByte;
begin
  Result := 0;
  LBitmap := FPDFBitmap_Create(CFormPageWidth, CFormPageHeight, 1);
  try
    FPDFBitmap_FillRect(LBitmap, 0, 0, CFormPageWidth, CFormPageHeight, $FFFFFFFF);
    APage.DrawFormFields(LBitmap, 0, 0, CFormPageWidth, CFormPageHeight, FPDF_ROTATE_0, 0);
    for LY := 0 to CFormPageHeight - 1 do
    begin
      LRow := PByte(FPDFBitmap_GetBuffer(LBitmap)) + LY * FPDFBitmap_GetStride(LBitmap);
      for LX := 0 to CFormPageWidth * 4 - 1 do
        Result := (UInt64(Result) * 31 + LRow[LX]) mod $FFFFFFFB;
    end;
  finally
    FPDFBitmap_Destroy(LBitmap);
  end;
end;

{ Enumeration }

procedure TPdfFormChoiceTests.TestWidgetTypesAndNames;
begin
  Assert.AreEqual(CWidgetsFieldCount, FDocument.Pages[0].FormFieldCount);
  Assert.AreEqual(Ord(fftCheckBox), Ord(Field(CCheckBoxIndex).FieldType));
  Assert.AreEqual(Ord(fftCheckBox), Ord(Field(CFixedCheckBoxIndex).FieldType));
  Assert.AreEqual(Ord(fftRadioButton), Ord(Field(CRadioAIndex).FieldType));
  Assert.AreEqual(Ord(fftRadioButton), Ord(Field(CRadioBIndex).FieldType));
  Assert.AreEqual(Ord(fftComboBox), Ord(Field(CComboIndex).FieldType));
  Assert.AreEqual(Ord(fftComboBox), Ord(Field(CEditComboIndex).FieldType));
  Assert.AreEqual(Ord(fftListBox), Ord(Field(CListIndex).FieldType));
  Assert.AreEqual(Ord(fftListBox), Ord(Field(CMultiListIndex).FieldType));
  Assert.AreEqual(CCheckBoxName, Field(CCheckBoxIndex).Name);
  Assert.AreEqual(CRadioGroupName, Field(CRadioAIndex).Name);
  Assert.AreEqual(CRadioGroupName, Field(CRadioBIndex).Name);
  Assert.AreEqual(CComboName, Field(CComboIndex).Name);
  Assert.AreEqual(CMultiListName, Field(CMultiListIndex).Name);
end;

{ Check boxes }

procedure TPdfFormChoiceTests.TestCheckBoxInitialState;
begin
  Assert.IsFalse(Field(CCheckBoxIndex).Checked, 'Agree');
  Assert.IsTrue(Field(CFixedCheckBoxIndex).Checked, 'Fixed');
  Assert.IsTrue(Field(CFixedCheckBoxIndex).IsReadOnly, 'Fixed is read-only');
end;

procedure TPdfFormChoiceTests.TestCheckBoxSetChecked;
begin
  Field(CCheckBoxIndex).Checked := True;
  Assert.IsTrue(Field(CCheckBoxIndex).Checked, 'checked');
  Field(CCheckBoxIndex).Checked := False;
  Assert.IsFalse(Field(CCheckBoxIndex).Checked, 'unchecked');
end;

procedure TPdfFormChoiceTests.TestCheckBoxSameValueIsNoOp;
begin
  Field(CCheckBoxIndex).Checked := False;
  Assert.IsFalse(Field(CCheckBoxIndex).Checked);
  // Same state as it already has: no error even for a read-only field
  Field(CFixedCheckBoxIndex).Checked := True;
  Assert.IsTrue(Field(CFixedCheckBoxIndex).Checked);
end;

procedure TPdfFormChoiceTests.TestCheckBoxReadOnlyRaises;
begin
  Assert.WillRaise(
    procedure
    begin
      Field(CFixedCheckBoxIndex).Checked := False;
    end, EPdfFormException);
  Assert.IsTrue(Field(CFixedCheckBoxIndex).Checked, 'State must not change');
end;

procedure TPdfFormChoiceTests.TestCheckedOnOtherTypeRaises;
begin
  Assert.WillRaise(
    procedure
    begin
      Assert.IsFalse(Field(CComboIndex).Checked);
    end, EPdfFormException);
  Assert.WillRaise(
    procedure
    begin
      Field(CListIndex).Checked := True;
    end, EPdfFormException);
end;

procedure TPdfFormChoiceTests.TestCheckBoxFiresInvalidate;
begin
  FDocument.Form.OnInvalidate := HandleInvalidate;
  Field(CCheckBoxIndex).Checked := True;
  Assert.IsTrue(FInvalidateCount > 0, 'OnInvalidate should fire');
end;

procedure TPdfFormChoiceTests.TestCheckBoxChangesRendering;
var
  LBefore, LAfter: Cardinal;
begin
  LBefore := RenderHash(FDocument.Pages[0]);
  Field(CCheckBoxIndex).Checked := True;
  LAfter := RenderHash(FDocument.Pages[0]);
  Assert.AreNotEqual(LBefore, LAfter, 'Checking the box should change the picture');
end;

{ Radio buttons }

procedure TPdfFormChoiceTests.TestRadioInitialState;
begin
  Assert.IsFalse(Field(CRadioAIndex).Checked, 'A');
  Assert.IsTrue(Field(CRadioBIndex).Checked, 'B');
end;

procedure TPdfFormChoiceTests.TestRadioCheckUnchecksOthers;
begin
  Field(CRadioAIndex).Checked := True;
  Assert.IsTrue(Field(CRadioAIndex).Checked, 'A');
  Assert.IsFalse(Field(CRadioBIndex).Checked, 'B');
  Field(CRadioBIndex).Checked := True;
  Assert.IsFalse(Field(CRadioAIndex).Checked, 'A again');
  Assert.IsTrue(Field(CRadioBIndex).Checked, 'B again');
end;

procedure TPdfFormChoiceTests.TestRadioUncheckRaises;
begin
  Assert.WillRaise(
    procedure
    begin
      Field(CRadioBIndex).Checked := False;
    end, EPdfFormException);
  Assert.IsTrue(Field(CRadioBIndex).Checked, 'B stays checked');
end;

{ Options }

procedure TPdfFormChoiceTests.TestOptionCountAndLabels;
begin
  Assert.AreEqual(3, Field(CComboIndex).OptionCount);
  Assert.AreEqual('Apple', Field(CComboIndex).Options[0]);
  Assert.AreEqual('Banana', Field(CComboIndex).Options[1]);
  Assert.AreEqual(3, Field(CListIndex).OptionCount);
  Assert.AreEqual('L', Field(CListIndex).Options[2]);
end;

procedure TPdfFormChoiceTests.TestOptionLabelUnicode;
begin
  Assert.AreEqual(CComboThirdOption, Field(CComboIndex).Options[2]);
end;

procedure TPdfFormChoiceTests.TestOptionLabelIsNotExportValue;
begin
  // The option list is [export label] pairs: the label is returned
  Assert.AreEqual('One', Field(CMultiListIndex).Options[0]);
  Assert.AreEqual('Two', Field(CMultiListIndex).Options[1]);
  Assert.AreEqual('Three', Field(CMultiListIndex).Options[2]);
end;

procedure TPdfFormChoiceTests.TestOptionIndexOutOfRangeRaises;
begin
  Assert.WillRaise(
    procedure
    begin
      Assert.AreEqual('', Field(CComboIndex).Options[3]);
    end, EPdfFormException);
  Assert.WillRaise(
    procedure
    begin
      Assert.IsFalse(Field(CComboIndex).IsOptionSelected(-1));
    end, EPdfFormException);
  Assert.WillRaise(
    procedure
    begin
      Field(CListIndex).SetOptionSelected(3, True);
    end, EPdfFormException);
end;

procedure TPdfFormChoiceTests.TestOptionsOnOtherTypeRaise;
begin
  Assert.WillRaise(
    procedure
    begin
      Assert.AreEqual(0, Field(CCheckBoxIndex).OptionCount);
    end, EPdfFormException);
  Assert.WillRaise(
    procedure
    begin
      Assert.AreEqual(-1, Field(CCheckBoxIndex).SelectedIndex);
    end, EPdfFormException);
end;

procedure TPdfFormChoiceTests.TestIsMultiSelect;
begin
  Assert.IsFalse(Field(CListIndex).IsMultiSelect, 'Size');
  Assert.IsTrue(Field(CMultiListIndex).IsMultiSelect, 'Tags');
  Assert.IsFalse(Field(CComboIndex).IsMultiSelect, 'Fruit');
end;

{ Selection }

procedure TPdfFormChoiceTests.TestInitialSelection;
begin
  Assert.AreEqual(1, Field(CComboIndex).SelectedIndex, 'Fruit');
  Assert.AreEqual(1, Field(CListIndex).SelectedIndex, 'Size');
  Assert.IsTrue(Field(CMultiListIndex).IsOptionSelected(0), 'Tags 0');
  Assert.IsFalse(Field(CMultiListIndex).IsOptionSelected(1), 'Tags 1');
  Assert.IsTrue(Field(CMultiListIndex).IsOptionSelected(2), 'Tags 2');
  Assert.AreEqual(0, Field(CMultiListIndex).SelectedIndex, 'Tags first');
end;

procedure TPdfFormChoiceTests.TestComboSelectedIndex;
begin
  Field(CComboIndex).SelectedIndex := 2;
  Assert.AreEqual(2, Field(CComboIndex).SelectedIndex);
  Assert.IsFalse(Field(CComboIndex).IsOptionSelected(1), 'Banana is no longer selected');
  Assert.AreEqual(CComboThirdOption, Field(CComboIndex).Value);
end;

procedure TPdfFormChoiceTests.TestListSelectedIndex;
begin
  Field(CListIndex).SelectedIndex := 0;
  Assert.AreEqual(0, Field(CListIndex).SelectedIndex);
  Assert.IsFalse(Field(CListIndex).IsOptionSelected(1), 'M is no longer selected');
  Assert.AreEqual('S', Field(CListIndex).Value);
end;

procedure TPdfFormChoiceTests.TestListClearSelection;
begin
  Field(CListIndex).SelectedIndex := -1;
  Assert.AreEqual(-1, Field(CListIndex).SelectedIndex);
end;

procedure TPdfFormChoiceTests.TestComboClearSelectionRaises;
begin
  Assert.WillRaise(
    procedure
    begin
      Field(CComboIndex).SelectedIndex := -1;
    end, EPdfFormException);
  Assert.AreEqual(1, Field(CComboIndex).SelectedIndex, 'Selection must stay');
end;

procedure TPdfFormChoiceTests.TestSelectedIndexOutOfRangeRaises;
begin
  Assert.WillRaise(
    procedure
    begin
      Field(CListIndex).SelectedIndex := 3;
    end, EPdfFormException);
  Assert.WillRaise(
    procedure
    begin
      Field(CListIndex).SelectedIndex := -2;
    end, EPdfFormException);
end;

procedure TPdfFormChoiceTests.TestMultiSelectOptions;
begin
  Field(CMultiListIndex).SetOptionSelected(1, True);
  Assert.IsTrue(Field(CMultiListIndex).IsOptionSelected(0), 'One stays');
  Assert.IsTrue(Field(CMultiListIndex).IsOptionSelected(1), 'Two added');
  Assert.IsTrue(Field(CMultiListIndex).IsOptionSelected(2), 'Three stays');
  Field(CMultiListIndex).SetOptionSelected(0, False);
  Assert.IsFalse(Field(CMultiListIndex).IsOptionSelected(0), 'One removed');
  Assert.IsTrue(Field(CMultiListIndex).IsOptionSelected(1), 'Two stays');
end;

procedure TPdfFormChoiceTests.TestMultiSelectSelectedIndexReplaces;
begin
  Field(CMultiListIndex).SelectedIndex := 1;
  Assert.IsFalse(Field(CMultiListIndex).IsOptionSelected(0), 'One');
  Assert.IsTrue(Field(CMultiListIndex).IsOptionSelected(1), 'Two');
  Assert.IsFalse(Field(CMultiListIndex).IsOptionSelected(2), 'Three');
end;

{ Text in combo boxes }

procedure TPdfFormChoiceTests.TestEditableComboValue;
begin
  Assert.AreEqual('Custom', Field(CEditComboIndex).Value);
  Field(CEditComboIndex).Value := 'Typed text';
  Assert.AreEqual('Typed text', Field(CEditComboIndex).Value);
end;

procedure TPdfFormChoiceTests.TestPlainComboValueRaises;
begin
  Assert.WillRaise(
    procedure
    begin
      Field(CComboIndex).Value := 'Typed';
    end, EPdfFormException);
end;

procedure TPdfFormChoiceTests.TestListValueRaises;
begin
  Assert.WillRaise(
    procedure
    begin
      Field(CListIndex).Value := 'Typed';
    end, EPdfFormException);
end;

initialization
  TDUnitX.RegisterTestFixture(TPdfFormChoiceTests);

end.
