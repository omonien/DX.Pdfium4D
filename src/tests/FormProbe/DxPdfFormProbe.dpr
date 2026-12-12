{*******************************************************************************
  DX Pdfium4D Form Probe

  Small FMX app that runs the form filling sequence on a device
  (iPhone, iPad, Android, Mac) and logs OK or FAIL per step.
  See README.md in this folder.

  Author: Olaf Monien
  Copyright (c) 2026 Olaf Monien
  License: MIT - see LICENSE file
*******************************************************************************}
program DxPdfFormProbe;

uses
  System.StartUpCopy,
  FMX.Forms,
  DX.Pdf.API in '..\..\DX.Pdf.API.pas',
  DX.Pdf.Document in '..\..\DX.Pdf.Document.pas',
  DX.Pdf.FormTestSupport in '..\DX.Pdf.FormTestSupport.pas',
  DX.Pdf.FormProbe.Runner in 'DX.Pdf.FormProbe.Runner.pas',
  Main.Form in 'Main.Form.pas' {FormProbe};

{$R *.res}

begin
  Application.Initialize;
  Application.CreateForm(TFormProbe, FormProbe);
  Application.Run;
end.
