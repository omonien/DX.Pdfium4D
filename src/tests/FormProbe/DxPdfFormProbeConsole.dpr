{*******************************************************************************
  DX Pdfium4D Form Probe (console)

  Same probe as DxPdfFormProbe, as a console program for desktop targets
  (Windows, macOS via PAServer, Linux). Exit code 0 when every step passed.

  Author: Olaf Monien
  Copyright (c) 2026 Olaf Monien
  License: MIT - see LICENSE file
*******************************************************************************}
program DxPdfFormProbeConsole;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  DX.Pdf.API in '..\..\DX.Pdf.API.pas',
  DX.Pdf.Document in '..\..\DX.Pdf.Document.pas',
  DX.Pdf.FormTestSupport in '..\DX.Pdf.FormTestSupport.pas',
  DX.Pdf.FormProbe.Runner in 'DX.Pdf.FormProbe.Runner.pas';

begin
  if RunFormProbe(
    procedure(const AMessage: string)
    begin
      Writeln(AMessage);
    end) then
    ExitCode := 0
  else
    ExitCode := 1;
end.
