{*******************************************************************************
  Unit: Main.Form

  Part of DX Pdfium4D - Delphi Cross-Platform Wrapper für Pdfium
  https://github.com/omonien/DX-Pdfium4D

  Description:
    Main form of the form filling probe. Runs the probe once the form is
    shown and writes every line to the memo, to the platform log (Log.d,
    NSLog on iOS) and to stderr, so "devicectl ... --console" shows it.
    Started with --autoexit the app quits after the run with exit code
    0 (all OK) or 1 (any FAIL).

  Author: Olaf Monien
  Copyright (c) 2026 Olaf Monien
  License: MIT - see LICENSE file
*******************************************************************************}
unit Main.Form;

interface

uses
  System.SysUtils,
  System.Classes,
  FMX.Types,
  FMX.Controls,
  FMX.Forms,
  FMX.Memo.Types,
  FMX.Controls.Presentation,
  FMX.ScrollBox,
  FMX.Memo;

type
  TFormProbe = class(TForm)
    MemoLog: TMemo;
    procedure FormShow(Sender: TObject);
  private
    FStarted: Boolean;
    procedure AddLog(const AMessage: string);
    procedure RunProbe;
  end;

var
  FormProbe: TFormProbe;

implementation

{$R *.fmx}

uses
  {$IFDEF POSIX}
  Posix.Unistd,
  {$ENDIF}
  DX.Pdf.FormProbe.Runner;

function HasAutoExitSwitch: Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 1 to ParamCount do
    if SameText(ParamStr(I), '--autoexit') then
      Exit(True);
end;

procedure TFormProbe.AddLog(const AMessage: string);
{$IFDEF POSIX}
var
  LBytes: TBytes;
{$ENDIF}
begin
  MemoLog.Lines.Add(AMessage);
  Log.d('[FormProbe] ' + AMessage);
  {$IFDEF POSIX}
  LBytes := TEncoding.UTF8.GetBytes('[FormProbe] ' + AMessage + #10);
  __write(STDERR_FILENO, @LBytes[0], Length(LBytes));
  {$ENDIF}
end;

procedure TFormProbe.FormShow(Sender: TObject);
begin
  if FStarted then
    Exit;
  FStarted := True;
  // Let the form paint first, then run
  TThread.ForceQueue(nil, RunProbe);
end;

procedure TFormProbe.RunProbe;
var
  LPassed: Boolean;
begin
  LPassed := RunFormProbe(AddLog);
  if HasAutoExitSwitch then
  begin
    if LPassed then
      Halt(0)
    else
      Halt(1);
  end;
end;

end.
