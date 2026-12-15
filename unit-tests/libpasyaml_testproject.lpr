program libpasyaml_testproject;

{$mode objfpc}{$H+}

uses
  Classes, consoletestrunner, pasyamltestcase, testcase_regressions;

{$IFDEF LSAN}
{ FPC programs exit without running libc atexit handlers, so LeakSanitizer
  has to be asked for the libyaml leak report explicitly. }
function LsanLeakCheck : Integer; cdecl;
  external name '__lsan_do_recoverable_leak_check';
{$ENDIF}

var
  App : TTestRunner;

begin
  DefaultFormat := fPlain;
  DefaultRunAllTests := True;
  App := TTestRunner.Create(nil);
  App.Initialize;
  App.Title := 'libPasYAML unit tests';
  App.Run;
  App.Free;
  {$IFDEF LSAN}
  if LsanLeakCheck <> 0 then
    ExitCode := 1;
  {$ENDIF}
end.
