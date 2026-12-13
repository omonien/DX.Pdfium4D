# DX Pdfium4D Form Probe

A small FMX app that runs the form filling sequence of `DX.Pdf.API` on a real
device and logs `OK` or `FAIL` for every step. It exists mainly for iPhone and
iPad, where running the DUnitX project is not practical, and where the
callbacks PDFium makes into Delphi (pointer, Integer and Double arguments on
ARM64) deserve a check on real hardware.

The probe uses the same test PDF and the same recording callbacks as
`DX.Pdf.Form.Tests` (see `..\DX.Pdf.FormTestSupport.pas`).

## What it checks

- record sizes of `FPDF_SYSTEMTIME` and `FPDF_FORMFILLINFO`
- `FPDF_GetFormType`, init with Version 0 (refused) and Version 1
- annotations, field type, read-only flag, name and value (UTF-16 with
  umlauts and an emoji, two-step buffer sizes)
- `FORM_SetFocusedAnnot`, `FORM_SelectAllText`, `FORM_ReplaceSelection`,
  `FORM_ForceToKillFocus` and the edited value
- the `Invalidate` callback (page pointer and the four Double values),
  `SetTimer` / `KillTimer`, and `Release` being called once on exit
- `FPDF_FFLDraw` painting the widgets
- the wrapper classes of `DX.Pdf.Document` (`TPdfForm`, `TPdfFormField`) on
  the same document: enumeration, reading and writing UTF-16 values, field
  rect, `DrawFormFields` and closing
- check box and radio state, combo and list box selection, and saving the
  filled document (`SaveToStream`) with a reload

The last line is `PROBE RESULT: PASS` or `PROBE RESULT: FAIL`. Every line goes
to the memo, to `Log.d` and on POSIX also to stderr. Started with
`--autoexit` the app quits after the run (exit code 0 or 1), which suits
`devicectl device process launch --console`.

`DxPdfFormProbeConsole.dpr` is the same probe as a console program for
desktop targets.

## PDFium for iOS

The project expects the device build of PDFium here (not in Git):

    lib\pdfium-bin\ios-device-arm64\libpdfium.dylib

Take `lib/libpdfium.dylib` from `pdfium-ios-device-arm64.tgz` of the
bblanchon/pdfium-binaries release that matches `lib\pdfium-bin\VERSION`
(chromium/7483 at the time of writing).

Two things to know about that file:

1. Its install name is `./libpdfium.dylib`. The app links against that
   name, and dyld cannot resolve a relative path inside an app bundle. Change
   it to `@rpath/libpdfium.dylib` before building (Delphi adds
   `-rpath @executable_path/`):

       install_name_tool -id @rpath/libpdfium.dylib libpdfium.dylib

2. The 7483 build has a minimum iOS version of 26.0. The linker warns about
   it (H2596), and the app needs a device on iOS 26 or later.

3. The bblanchon dylib carries no code signature of its own, and iOS refuses
   to load unsigned code. The Delphi Forge signs nested dylibs only when they
   are in the `Frameworks` folder of the bundle. So the deployment puts the
   dylib into `Frameworks`, and the project adds
   `-rpath @executable_path/Frameworks` for iOSDevice64 so that dyld finds
   `@rpath/libpdfium.dylib` there. With the dylib in the bundle root the app
   stops at launch with "missing code signature". An ad hoc signature made
   with rcodesign is refused as well ("code signature invalid").

On iOS, `Halt` ends the app with runtime error 217, so a failed run shows
exit code 217 instead of 1. The line `PROBE RESULT` is what counts.
