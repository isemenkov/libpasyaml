program libpasyaml_benchmark;

{$mode objfpc}{$H+}

uses
  SysUtils, DateUtils, pasyaml;

type
  TBenchProc = procedure (N : Integer);

const
  SmallConfig =
    'title   : Finex 2011'                                        + LineEnding +
    'img_url : /finex/html/img'                                   + LineEnding +
    'nodes:'                                                      + LineEnding +
    '  name: controller'                                          + LineEnding +
    '  nics:'                                                     + LineEnding +
    '    management_network: eth0'                                + LineEnding +
    '    data_network: eth1'                                      + LineEnding +
    'hobbies: [hiking, movies, riding bike]'                      + LineEnding +
    'friends:'                                                    + LineEnding +
    '  - name: Steph'                                             + LineEnding +
    '    age: 22'                                                 + LineEnding +
    '  - {name: Adam, age: 22}'                                   + LineEnding +
    'age: 23'                                                     + LineEnding +
    'gpa: 3.5'                                                    + LineEnding +
    'birthday: 1994-02-06 14:33:22';

var
  OldMM, CountingMM : TMemoryManager;
  AllocCount : QWord = 0;
  Sink : Int64 = 0;
  LargeConfig : String;

function CountingGetMem (Size : PtrUInt) : Pointer;
begin
  Inc(AllocCount);
  Result := OldMM.GetMem(Size);
end;

function CountingAllocMem (Size : PtrUInt) : Pointer;
begin
  Inc(AllocCount);
  Result := OldMM.AllocMem(Size);
end;

function BuildLargeConfig (AItems : Integer) : String;
var
  Index, Position : Integer;

  procedure Append (const AText : String);
  begin
    if Position + Length(AText) > Length(Result) then
      SetLength(Result, 2 * (Position + Length(AText)));
    Move(AText[1], Result[Position + 1], Length(AText));
    Inc(Position, Length(AText));
  end;

begin
  Result := '';
  SetLength(Result, AItems * 64);
  Position := 0;
  Append('items:' + LineEnding);
  for Index := 0 to AItems - 1 do
    Append('  - id: ' + IntToStr(Index) + LineEnding + '    name: item' +
      IntToStr(Index) + LineEnding + '    tags: [a, b, c]' + LineEnding);
  SetLength(Result, Position);
end;

procedure BenchParseSmall (N : Integer);
var
  Yaml : TYamlFile;
  Index : Integer;
begin
  Yaml := TYamlFile.Create;
  for Index := 1 to N do
  begin
    FreeAndNil(Yaml);
    Yaml := TYamlFile.Create;
    Yaml.Parse(SmallConfig);
  end;
  Inc(Sink, Length(Yaml.Value['title'].AsString));
  FreeAndNil(Yaml);
end;

procedure BenchParseLarge (N : Integer);
var
  Yaml : TYamlFile;
  Index : Integer;
begin
  for Index := 1 to N do
  begin
    Yaml := TYamlFile.Create;
    Yaml.Parse(LargeConfig);
    Inc(Sink, Length(Yaml.Value['title'].AsString));
    FreeAndNil(Yaml);
  end;
end;

procedure BenchPathLookup (N : Integer);
var
  Yaml : TYamlFile;
  Index : Integer;
begin
  Yaml := TYamlFile.Create;
  Yaml.Parse(SmallConfig);
  for Index := 1 to N do
    Inc(Sink, Length(Yaml.Value['nodes.nics.data_network'].AsString));
  FreeAndNil(Yaml);
end;

procedure BenchChainedLookup (N : Integer);
var
  Yaml : TYamlFile;
  Index : Integer;
begin
  Yaml := TYamlFile.Create;
  Yaml.Parse(SmallConfig);
  for Index := 1 to N do
    Inc(Sink, Length(Yaml.Value['nodes'].Value['nics']
      .Value['data_network'].AsString));
  FreeAndNil(Yaml);
end;

procedure BenchIterate (N : Integer);
var
  Yaml : TYamlFile;
  Item : TYamlFile.TOptionReader;
  Count : Integer;
begin
  Yaml := TYamlFile.Create;
  Yaml.Parse(LargeConfig);
  Count := 0;
  while Count < N do
    for Item in Yaml.Value['items'].AsSequence do
    begin
      Inc(Sink, Length(Item.Value['name'].AsString));
      Inc(Count);
      if Count >= N then
        Break;
    end;
  FreeAndNil(Yaml);
end;

procedure BenchAsInteger (N : Integer);
var
  Yaml : TYamlFile;
  Reader : TYamlFile.TOptionReader;
  Index : Integer;
begin
  Yaml := TYamlFile.Create;
  Yaml.Parse(SmallConfig);
  Reader := Yaml.Value['age'];
  for Index := 1 to N do
    Inc(Sink, Reader.AsInteger);
  FreeAndNil(Yaml);
end;

procedure BenchAsFloat (N : Integer);
var
  Yaml : TYamlFile;
  Reader : TYamlFile.TOptionReader;
  Index : Integer;
begin
  Yaml := TYamlFile.Create;
  Yaml.Parse(SmallConfig);
  Reader := Yaml.Value['gpa'];
  for Index := 1 to N do
    Inc(Sink, Trunc(Reader.AsFloat));
  FreeAndNil(Yaml);
end;

procedure BenchAsDateTime (N : Integer);
var
  Yaml : TYamlFile;
  Reader : TYamlFile.TOptionReader;
  Index : Integer;
begin
  Yaml := TYamlFile.Create;
  Yaml.Parse(SmallConfig);
  Reader := Yaml.Value['birthday'];
  for Index := 1 to N do
    Inc(Sink, Trunc(Reader.AsDateTime));
  FreeAndNil(Yaml);
end;

procedure Run (const AName : String; AProc : TBenchProc; N : Integer);
var
  Start : TDateTime;
  Ms : Int64;
  Allocs : QWord;
  HeapBefore, Leaked : PtrInt;
begin
  if N < 1 then
    N := 1;
  AProc(N div 100);
  HeapBefore := GetFPCHeapStatus.CurrHeapUsed;
  AllocCount := 0;
  Start := Now;
  AProc(N);
  Ms := MilliSecondsBetween(Now, Start);
  Allocs := AllocCount;
  Leaked := PtrInt(GetFPCHeapStatus.CurrHeapUsed) - HeapBefore;
  WriteLn(Format('%-26s %10d %8d %12.1f %10.2f %14d',
    [AName, N, Ms, Ms * 1e6 / N, Allocs / N, Leaked]));
end;

var
  Scale : Integer = 1;

begin
  if ParamCount > 0 then
    Scale := StrToIntDef(ParamStr(1), 1);

  LargeConfig := BuildLargeConfig(10000);

  GetMemoryManager(OldMM);
  CountingMM := OldMM;
  CountingMM.GetMem := @CountingGetMem;
  CountingMM.AllocMem := @CountingAllocMem;
  SetMemoryManager(CountingMM);

  WriteLn(Format('%-26s %10s %8s %12s %10s %14s',
    ['benchmark', 'n', 'ms', 'ns/op', 'allocs/op', 'leaked bytes']));
  Run('Parse small config', @BenchParseSmall, 20000 * Scale);
  Run('Parse 10000 items', @BenchParseLarge, 20 * Scale);
  Run('Value path lookup', @BenchPathLookup, 1000000 * Scale);
  Run('Value chained lookup', @BenchChainedLookup, 1000000 * Scale);
  Run('Sequence for-in', @BenchIterate, 1000000 * Scale);
  Run('AsInteger', @BenchAsInteger, 1000000 * Scale);
  Run('AsFloat', @BenchAsFloat, 1000000 * Scale);
  Run('AsDateTime', @BenchAsDateTime, 1000000 * Scale);

  SetMemoryManager(OldMM);
  if Sink = 0 then
    WriteLn;
end.
