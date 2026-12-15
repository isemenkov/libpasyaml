unit testcase_regressions;

{$mode objfpc}{$H+}

interface

uses
  SysUtils, DateUtils, Math, fpcunit, testregistry, testhelpers, pasyaml;

type
  TYamlRegressionTestCase = class(TLeakCheckTestCase)
  private
    FYaml : TYamlFile;

    procedure ParseBroken;
    procedure ParseUnknownAlias;
    procedure ParseDeepNesting;
    procedure ParseComplexKey;
    procedure ParseBrokenMerge;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Parse_Twice_ReplacesDocument;
    procedure Parse_InvalidYaml_RaisesParseError;
    procedure Parse_InvalidYaml_ReportsPosition;
    procedure Parse_InvalidYaml_LeavesFileEmpty;
    procedure Parse_AfterError_ParsesAgain;
    procedure Parse_EmptyString_IsEmpty;
    procedure Parse_CommentsOnly_IsEmpty;
    procedure Parse_MultipleDocuments_LoadsFirst;
    procedure Parse_EmptyValue_IsEmptyScalar;
    procedure Parse_DuplicateKey_LastWins;
    procedure Parse_QuotedKeysAndValues;
    procedure Parse_FlowCollections;
    procedure Parse_NestedFlowSequence;
    procedure Parse_BlockScalarChomping;
    procedure Parse_CrLfLineBreaks;
    procedure Parse_Utf8Value;
    procedure Parse_ScalarRoot;
    procedure Parse_AnchorOnMap_AliasSharesMap;
    procedure Parse_AnchorOnSequence_AliasSharesSequence;
    procedure Parse_AliasInSequence;
    procedure Parse_MergeKey_ExplicitKeysWin;
    procedure Parse_MergeKeySequence_FirstSourceWins;
    procedure Parse_MergeKeyNotMapping_Raises;
    procedure Parse_UnknownAlias_Raises;
    procedure Parse_RecursiveAlias_DoesNotHang;
    procedure Parse_DeepNesting_Raises;
    procedure Parse_ComplexKey_Raises;
    procedure Parse_LargeDocument;
    procedure Value_MissingKey_ReturnsEmptyReader;
    procedure Value_MissingNestedKey_ReturnsEmptyReader;
    procedure Value_PathThroughScalar_ReturnsEmptyReader;
    procedure Value_KeyWithDelimiter;
    procedure Value_PathBacktracksOverDelimiterKeys;
    procedure Value_SequenceIndexPath;
    procedure Value_EmptyDelimiter_UsesWholeKey;
    procedure Value_MultiCharDelimiter;
    procedure AsString_NonScalar_ReturnsEmpty;
    procedure AsInteger_NonScalar_Raises;
    procedure AsFloat_IgnoresLocaleDecimalSeparator;
    procedure AsFloat_SpecialValues;
    procedure AsDateTime_DateOnly;
    procedure AsDateTime_FractionAndTimeZone;
    procedure AsDateTime_LowerCaseSeparator;
    procedure AsDateTime_Invalid_Raises;
    procedure Enumerator_CurrentDoesNotAdvance;
    procedure Enumerator_NonSequence_IsEmpty;
    procedure Enumerator_EmptySequence_IsEmpty;
    procedure Reader_Standalone_IsEmpty;
  end;

implementation

procedure TYamlRegressionTestCase.SetUp;
begin
  inherited SetUp;
  FYaml := TYamlFile.Create;
end;

procedure TYamlRegressionTestCase.TearDown;
begin
  FreeAndNil(FYaml);
  inherited TearDown;
end;

procedure TYamlRegressionTestCase.ParseBroken;
begin
  FYaml.Parse('key: [1, 2' + sLineBreak + 'other: value');
end;

procedure TYamlRegressionTestCase.ParseUnknownAlias;
begin
  FYaml.Parse('a: *missing');
end;

procedure TYamlRegressionTestCase.ParseDeepNesting;
begin
  FYaml.Parse(StringOfChar('[', 2000) + StringOfChar(']', 2000));
end;

procedure TYamlRegressionTestCase.ParseComplexKey;
begin
  FYaml.Parse('? [a, b]' + sLineBreak + ': value');
end;

procedure TYamlRegressionTestCase.ParseBrokenMerge;
begin
  FYaml.Parse('a:' + sLineBreak + '  <<: [1, 2]');
end;

procedure TYamlRegressionTestCase.Parse_Twice_ReplacesDocument;
begin
  FYaml.Parse('first: 1' + sLineBreak + 'shared: a');
  FYaml.Parse('second: 2' + sLineBreak + 'shared: b');

  AssertFalse(FYaml.Value['first'].IsScalar);
  AssertEquals(2, FYaml.Value['second'].AsInteger);
  AssertEquals('b', FYaml.Value['shared'].AsString);
end;

procedure TYamlRegressionTestCase.Parse_InvalidYaml_RaisesParseError;
begin
  AssertException(EYamlParseError, @ParseBroken);
end;

procedure TYamlRegressionTestCase.Parse_InvalidYaml_ReportsPosition;
begin
  try
    FYaml.Parse('a: 1' + sLineBreak + 'b: [1' + sLineBreak + 'c: 2');
    Fail('EYamlParseError expected');
  except
    on E : EYamlParseError do
    begin
      AssertTrue(E.Line >= 2);
      AssertTrue(E.Column >= 1);
      AssertTrue(Pos('line', E.Message) > 0);
    end;
  end;
end;

procedure TYamlRegressionTestCase.Parse_InvalidYaml_LeavesFileEmpty;
begin
  FYaml.Parse('key: value');
  AssertException(EYamlParseError, @ParseBroken);

  AssertFalse(FYaml.IsMap);
  AssertFalse(FYaml.Value['key'].IsScalar);
end;

procedure TYamlRegressionTestCase.Parse_AfterError_ParsesAgain;
begin
  AssertException(EYamlParseError, @ParseBroken);
  FYaml.Parse('key: value');

  AssertEquals('value', FYaml.Value['key'].AsString);
end;

procedure TYamlRegressionTestCase.Parse_EmptyString_IsEmpty;
begin
  FYaml.Parse('');

  AssertFalse(FYaml.IsMap);
  AssertFalse(FYaml.IsSequence);
  AssertEquals('', FYaml.Value['key'].AsString);
end;

procedure TYamlRegressionTestCase.Parse_CommentsOnly_IsEmpty;
begin
  FYaml.Parse('# comment' + sLineBreak + '# another');

  AssertFalse(FYaml.IsMap);
  AssertFalse(FYaml.IsSequence);
end;

procedure TYamlRegressionTestCase.Parse_MultipleDocuments_LoadsFirst;
begin
  FYaml.Parse('---' + sLineBreak + 'a: 1' + sLineBreak + '---' + sLineBreak +
    'b: 2');

  AssertEquals(1, FYaml.Value['a'].AsInteger);
  AssertFalse(FYaml.Value['b'].IsScalar);
end;

procedure TYamlRegressionTestCase.Parse_EmptyValue_IsEmptyScalar;
begin
  FYaml.Parse('empty:' + sLineBreak + 'next: value' + sLineBreak +
    'last:');

  AssertTrue(FYaml.Value['empty'].IsScalar);
  AssertEquals('', FYaml.Value['empty'].AsString);
  AssertEquals('value', FYaml.Value['next'].AsString);
  AssertTrue(FYaml.Value['last'].IsScalar);
end;

procedure TYamlRegressionTestCase.Parse_DuplicateKey_LastWins;
begin
  FYaml.Parse('key: 1' + sLineBreak + 'key: 2');

  AssertEquals(2, FYaml.Value['key'].AsInteger);
end;

procedure TYamlRegressionTestCase.Parse_QuotedKeysAndValues;
begin
  FYaml.Parse('"quoted key": ''a: b # c''' + sLineBreak +
    'url: "http://example.com/#x"' + sLineBreak +
    'escaped: "tab\there"');

  AssertEquals('a: b # c', FYaml.Value['quoted key'].AsString);
  AssertEquals('http://example.com/#x', FYaml.Value['url'].AsString);
  AssertEquals('tab'#9'here', FYaml.Value['escaped'].AsString);
end;

procedure TYamlRegressionTestCase.Parse_FlowCollections;
begin
  FYaml.Parse('point: {x: 1, y: 2}' + sLineBreak +
    'list: [a, {k: v}, [1, 2]]');

  AssertEquals(1, FYaml.Value['point.x'].AsInteger);
  AssertEquals(2, FYaml.Value['point.y'].AsInteger);
  AssertEquals('a', FYaml.Value['list.0'].AsString);
  AssertEquals('v', FYaml.Value['list.1.k'].AsString);
  AssertEquals(2, FYaml.Value['list.2.1'].AsInteger);
end;

procedure TYamlRegressionTestCase.Parse_NestedFlowSequence;
var
  Item : TYamlFile.TOptionReader;
  Count : Integer;
begin
  FYaml.Parse('[[1, 2], [3]]');

  AssertTrue(FYaml.IsSequence);
  Count := 0;
  for Item in FYaml.AsSequence do
  begin
    AssertTrue(Item.IsSequence);
    Inc(Count);
  end;
  AssertEquals(2, Count);
  AssertEquals(3, FYaml.Value['1.0'].AsInteger);
end;

procedure TYamlRegressionTestCase.Parse_BlockScalarChomping;
begin
  FYaml.Parse('strip: |-' + sLineBreak + '  text' + sLineBreak +
    'keep: |+' + sLineBreak + '  text' + sLineBreak + sLineBreak +
    'end: 1');

  AssertEquals('text', FYaml.Value['strip'].AsString);
  AssertEquals('text' + #10#10, FYaml.Value['keep'].AsString);
end;

procedure TYamlRegressionTestCase.Parse_CrLfLineBreaks;
begin
  FYaml.Parse('a: 1'#13#10'b:'#13#10'  c: 2'#13#10);

  AssertEquals(1, FYaml.Value['a'].AsInteger);
  AssertEquals(2, FYaml.Value['b.c'].AsInteger);
end;

procedure TYamlRegressionTestCase.Parse_Utf8Value;
const
  Text = #$D0#$9F#$D1#$80#$D0#$B8#$D0#$B2#$D1#$96#$D1#$82;
begin
  FYaml.Parse('greeting: ' + Text + sLineBreak + Text + ': key');

  AssertEquals(Text, FYaml.Value['greeting'].AsString);
  AssertEquals('key', FYaml.Value[Text].AsString);
end;

procedure TYamlRegressionTestCase.Parse_ScalarRoot;
begin
  FYaml.Parse('just a scalar');

  AssertFalse(FYaml.IsMap);
  AssertFalse(FYaml.IsSequence);
  AssertFalse(FYaml.Value['x'].IsScalar);
end;

procedure TYamlRegressionTestCase.Parse_AnchorOnMap_AliasSharesMap;
begin
  FYaml.Parse('base: &b' + sLineBreak + '  host: localhost' + sLineBreak +
    '  port: 80' + sLineBreak + 'copy: *b');

  AssertTrue(FYaml.Value['copy'].IsMap);
  AssertEquals('localhost', FYaml.Value['copy.host'].AsString);
  AssertEquals(80, FYaml.Value['copy.port'].AsInteger);
end;

procedure TYamlRegressionTestCase.Parse_AnchorOnSequence_AliasSharesSequence;
begin
  FYaml.Parse('a: &list [1, 2, 3]' + sLineBreak + 'b: *list');

  AssertTrue(FYaml.Value['b'].IsSequence);
  AssertEquals(3, FYaml.Value['b.2'].AsInteger);
end;

procedure TYamlRegressionTestCase.Parse_AliasInSequence;
begin
  FYaml.Parse('name: &n value' + sLineBreak + 'list:' + sLineBreak +
    '  - *n' + sLineBreak + '  - other');

  AssertEquals('value', FYaml.Value['list.0'].AsString);
  AssertEquals('other', FYaml.Value['list.1'].AsString);
end;

procedure TYamlRegressionTestCase.Parse_MergeKey_ExplicitKeysWin;
begin
  FYaml.Parse('defaults: &d' + sLineBreak + '  adapter: postgres' +
    sLineBreak + '  host: localhost' + sLineBreak + 'dev:' + sLineBreak +
    '  host: dev.local' + sLineBreak + '  <<: *d');

  AssertEquals('postgres', FYaml.Value['dev.adapter'].AsString);
  AssertEquals('dev.local', FYaml.Value['dev.host'].AsString);
  AssertFalse(FYaml.Value['dev.<<'].IsMap);
  AssertEquals('localhost', FYaml.Value['defaults.host'].AsString);
end;

procedure TYamlRegressionTestCase.Parse_MergeKeySequence_FirstSourceWins;
begin
  FYaml.Parse('a: &a {x: 1, y: 1}' + sLineBreak + 'b: &b {x: 2, z: 2}' +
    sLineBreak + 'c:' + sLineBreak + '  <<: [*a, *b]');

  AssertEquals(1, FYaml.Value['c.x'].AsInteger);
  AssertEquals(1, FYaml.Value['c.y'].AsInteger);
  AssertEquals(2, FYaml.Value['c.z'].AsInteger);
end;

procedure TYamlRegressionTestCase.Parse_MergeKeyNotMapping_Raises;
begin
  AssertException(EYamlParseError, @ParseBrokenMerge);
end;

procedure TYamlRegressionTestCase.Parse_UnknownAlias_Raises;
begin
  AssertException(EYamlParseError, @ParseUnknownAlias);
end;

procedure TYamlRegressionTestCase.Parse_RecursiveAlias_DoesNotHang;
begin
  FYaml.Parse('a: &a [1, *a]');

  AssertTrue(FYaml.Value['a'].IsSequence);
  AssertEquals(1, FYaml.Value['a.1.1.1.0'].AsInteger);
end;

procedure TYamlRegressionTestCase.Parse_DeepNesting_Raises;
begin
  AssertException(EYamlParseError, @ParseDeepNesting);
end;

procedure TYamlRegressionTestCase.Parse_ComplexKey_Raises;
begin
  AssertException(EYamlParseError, @ParseComplexKey);
end;

procedure TYamlRegressionTestCase.Parse_LargeDocument;
var
  Config : String;
  Index : Integer;
begin
  Config := 'items:' + sLineBreak;
  for Index := 0 to 4999 do
    Config := Config + '  - id: ' + IntToStr(Index) + sLineBreak +
      '    name: item' + IntToStr(Index) + sLineBreak;
  FYaml.Parse(Config);

  AssertEquals(0, FYaml.Value['items.0.id'].AsInteger);
  AssertEquals('item4999', FYaml.Value['items.4999.name'].AsString);
  AssertFalse(FYaml.Value['items.5000'].IsMap);
end;

procedure TYamlRegressionTestCase.Value_MissingKey_ReturnsEmptyReader;
begin
  FYaml.Parse('key: value');

  AssertFalse(FYaml.Value['missing'].IsScalar);
  AssertFalse(FYaml.Value['missing'].IsMap);
  AssertFalse(FYaml.Value['missing'].IsSequence);
  AssertEquals('', FYaml.Value['missing'].AsString);
end;

procedure TYamlRegressionTestCase.Value_MissingNestedKey_ReturnsEmptyReader;
begin
  FYaml.Parse('a:' + sLineBreak + '  b: 1');

  AssertFalse(FYaml.Value['a.c'].IsScalar);
  AssertFalse(FYaml.Value['x.y.z'].IsScalar);
  AssertFalse(FYaml.Value['a'].Value['c'].Value['d'].IsScalar);
end;

procedure TYamlRegressionTestCase.Value_PathThroughScalar_ReturnsEmptyReader;
begin
  FYaml.Parse('a: scalar');

  AssertFalse(FYaml.Value['a.b'].IsScalar);
end;

procedure TYamlRegressionTestCase.Value_KeyWithDelimiter;
begin
  FYaml.Parse('ntp.servers: pool' + sLineBreak + 'attrs:' + sLineBreak +
    '  ntp.servers: inner');

  AssertEquals('pool', FYaml.Value['ntp.servers'].AsString);
  AssertEquals('inner', FYaml.Value['attrs.ntp.servers'].AsString);
end;

procedure TYamlRegressionTestCase.Value_PathBacktracksOverDelimiterKeys;
begin
  FYaml.Parse('a:' + sLineBreak + '  x: 1' + sLineBreak + 'a.b:' +
    sLineBreak + '  c: 2');

  AssertEquals(2, FYaml.Value['a.b.c'].AsInteger);
  AssertEquals(1, FYaml.Value['a.x'].AsInteger);
end;

procedure TYamlRegressionTestCase.Value_SequenceIndexPath;
begin
  FYaml.Parse('list:' + sLineBreak + '  - a' + sLineBreak + '  - b');

  AssertEquals('a', FYaml.Value['list.0'].AsString);
  AssertEquals('b', FYaml.Value['list.1'].AsString);
  AssertFalse(FYaml.Value['list.2'].IsScalar);
  AssertFalse(FYaml.Value['list.-1'].IsScalar);
  AssertFalse(FYaml.Value['list.x'].IsScalar);
end;

procedure TYamlRegressionTestCase.Value_EmptyDelimiter_UsesWholeKey;
var
  Yaml : TYamlFile;
begin
  Yaml := TYamlFile.Create('');
  try
    Yaml.Parse('a.b: 1' + sLineBreak + 'a:' + sLineBreak + '  b: 2');

    AssertEquals(1, Yaml.Value['a.b'].AsInteger);
    AssertEquals(2, Yaml.Value['a'].Value['b'].AsInteger);
  finally
    FreeAndNil(Yaml);
  end;
end;

procedure TYamlRegressionTestCase.Value_MultiCharDelimiter;
var
  Yaml : TYamlFile;
begin
  Yaml := TYamlFile.Create('::');
  try
    Yaml.Parse('a:' + sLineBreak + '  b:' + sLineBreak + '    c: 3');

    AssertEquals(3, Yaml.Value['a::b::c'].AsInteger);
  finally
    FreeAndNil(Yaml);
  end;
end;

procedure TYamlRegressionTestCase.AsString_NonScalar_ReturnsEmpty;
begin
  FYaml.Parse('map:' + sLineBreak + '  k: v' + sLineBreak + 'seq: [1]');

  AssertEquals('', FYaml.Value['map'].AsString);
  AssertEquals('', FYaml.Value['seq'].AsString);
end;

procedure TYamlRegressionTestCase.AsInteger_NonScalar_Raises;
var
  Raised : Boolean;
begin
  FYaml.Parse('map:' + sLineBreak + '  k: v');

  Raised := False;
  try
    FYaml.Value['map'].AsInteger;
  except
    on E : EConvertError do
      Raised := True;
  end;
  AssertTrue(Raised);
end;

procedure TYamlRegressionTestCase.AsFloat_IgnoresLocaleDecimalSeparator;
var
  Separator : Char;
begin
  FYaml.Parse('value: 3.5' + sLineBreak + 'exp: -1.25e+2');
  Separator := DefaultFormatSettings.DecimalSeparator;
  DefaultFormatSettings.DecimalSeparator := ',';
  try
    AssertEquals(3.5, FYaml.Value['value'].AsFloat, 0);
    AssertEquals(-125.0, FYaml.Value['exp'].AsFloat, 0);
  finally
    DefaultFormatSettings.DecimalSeparator := Separator;
  end;
end;

procedure TYamlRegressionTestCase.AsFloat_SpecialValues;
begin
  FYaml.Parse('pos: .inf' + sLineBreak + 'neg: -.Inf' + sLineBreak +
    'nan: .NaN');

  AssertTrue(IsInfinite(FYaml.Value['pos'].AsFloat));
  AssertTrue(FYaml.Value['pos'].AsFloat > 0);
  AssertTrue(FYaml.Value['neg'].AsFloat < 0);
  AssertTrue(IsNan(FYaml.Value['nan'].AsFloat));
end;

procedure TYamlRegressionTestCase.AsDateTime_DateOnly;
begin
  FYaml.Parse('date: 2002-12-14');

  AssertTrue(SameDateTime(EncodeDate(2002, 12, 14),
    FYaml.Value['date'].AsDateTime));
  AssertTrue(SameDate(EncodeDate(2002, 12, 14), FYaml.Value['date'].AsDate));
end;

procedure TYamlRegressionTestCase.AsDateTime_FractionAndTimeZone;
begin
  FYaml.Parse('utc: 2001-12-14T21:59:43.10Z' + sLineBreak +
    'zone: 2001-12-14t21:59:43.10-05:00' + sLineBreak +
    'spaced: 2001-12-14 21:59:43.10 -5' + sLineBreak +
    'short: 2001-1-2 3:04:05');

  AssertTrue(SameDateTime(EncodeDateTime(2001, 12, 14, 21, 59, 43, 100),
    FYaml.Value['utc'].AsDateTime));
  AssertTrue(SameDateTime(EncodeDateTime(2001, 12, 15, 2, 59, 43, 100),
    FYaml.Value['zone'].AsDateTime));
  AssertTrue(SameDateTime(EncodeDateTime(2001, 12, 15, 2, 59, 43, 100),
    FYaml.Value['spaced'].AsDateTime));
  AssertTrue(SameDateTime(EncodeDateTime(2001, 1, 2, 3, 4, 5, 0),
    FYaml.Value['short'].AsDateTime));
  AssertTrue(SameTime(EncodeTime(21, 59, 43, 100),
    FYaml.Value['utc'].AsTime));
end;

procedure TYamlRegressionTestCase.AsDateTime_LowerCaseSeparator;
begin
  FYaml.Parse('a: 2020-02-29t00:00:00');

  AssertTrue(SameDateTime(EncodeDate(2020, 2, 29),
    FYaml.Value['a'].AsDateTime));
end;

procedure TYamlRegressionTestCase.AsDateTime_Invalid_Raises;
const
  Invalid : array [0 .. 6] of String = ('text', '2001-13-01', '2001-02-30',
    '2001-12-14 25:00:00', '2001-12-14T10:00', '2001-12-14T10:00:00X',
    '01-12-14');
var
  Index : Integer;
  Raised : Boolean;
  Config : String;
begin
  Config := '';
  for Index := Low(Invalid) to High(Invalid) do
    Config := Config + 'v' + IntToStr(Index) + ': "' + Invalid[Index] + '"' +
      sLineBreak;
  FYaml.Parse(Config);

  for Index := Low(Invalid) to High(Invalid) do
  begin
    Raised := False;
    try
      FYaml.Value['v' + IntToStr(Index)].AsDateTime;
    except
      on E : EConvertError do
        Raised := True;
    end;
    AssertTrue(Invalid[Index], Raised);
  end;
end;

procedure TYamlRegressionTestCase.Enumerator_CurrentDoesNotAdvance;
var
  Enumerator : TYamlFile.TOptionReader.TSequenceEnumerator;
begin
  FYaml.Parse('- a' + sLineBreak + '- b');

  Enumerator := FYaml.AsSequence;
  try
    AssertTrue(Enumerator.MoveNext);
    AssertEquals('a', Enumerator.Current.AsString);
    AssertEquals('a', Enumerator.Current.AsString);
    AssertTrue(Enumerator.MoveNext);
    AssertEquals('b', Enumerator.Current.AsString);
    AssertFalse(Enumerator.MoveNext);
  finally
    FreeAndNil(Enumerator);
  end;
end;

procedure TYamlRegressionTestCase.Enumerator_NonSequence_IsEmpty;
var
  Item : TYamlFile.TOptionReader;
  Count : Integer;
begin
  FYaml.Parse('map:' + sLineBreak + '  k: v');

  Count := 0;
  for Item in FYaml.Value['map'].AsSequence do
    Inc(Count);
  for Item in FYaml.Value['missing'].AsSequence do
    Inc(Count);
  for Item in FYaml.AsSequence do
    Inc(Count);
  AssertEquals(0, Count);
end;

procedure TYamlRegressionTestCase.Enumerator_EmptySequence_IsEmpty;
var
  Item : TYamlFile.TOptionReader;
  Count : Integer;
begin
  FYaml.Parse('list: []');

  AssertTrue(FYaml.Value['list'].IsSequence);
  Count := 0;
  for Item in FYaml.Value['list'].AsSequence do
    Inc(Count);
  AssertEquals(0, Count);
end;

procedure TYamlRegressionTestCase.Reader_Standalone_IsEmpty;
var
  Reader : TYamlFile.TOptionReader;
begin
  Reader := TYamlFile.TOptionReader.Create;
  try
    AssertFalse(Reader.IsScalar);
    AssertEquals('', Reader.Value['a.b'].AsString);
  finally
    FreeAndNil(Reader);
  end;
end;

initialization
  RegisterTest(TYamlRegressionTestCase);
end.
