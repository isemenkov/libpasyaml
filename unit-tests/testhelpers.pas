unit testhelpers;

{$mode objfpc}{$H+}

interface

uses
  SysUtils, fpcunit;

type
  { Fails a test which leaves heap memory allocated after its TearDown. }
  TLeakCheckTestCase = class(TTestCase)
  protected
    procedure RunBare; override;
  end;

implementation

procedure TLeakCheckTestCase.RunBare;
var
  HeapUsed : PtrUInt;
begin
  HeapUsed := GetFPCHeapStatus.CurrHeapUsed;
  inherited RunBare;
  if GetFPCHeapStatus.CurrHeapUsed <> HeapUsed then
    Fail(Format('Heap leak: %d bytes',
      [PtrInt(GetFPCHeapStatus.CurrHeapUsed) - PtrInt(HeapUsed)]));
end;

end.
