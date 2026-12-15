(******************************************************************************)
(*                                 libPasYAML                                 *)
(*                object pascal wrapper around libyaml library                *)
(*                       https://github.com/yaml/libyaml                      *)
(*                                                                            *)
(* Copyright (c) 2020 - 2021                                Ivan Semenkov     *)
(* https://github.com/isemenkov/libpasyaml                  ivan@semenkov.pro *)
(*                                                          Ukraine           *)
(******************************************************************************)
(*                                                                            *)
(* This source  is free software;  you can redistribute  it and/or modify  it *)
(* under the terms of the GNU General Public License as published by the Free *)
(* Software Foundation; either version 3 of the License.                      *)
(*                                                                            *)
(* This code is distributed in the  hope that it will  be useful, but WITHOUT *)
(* ANY  WARRANTY;  without even  the implied  warranty of MERCHANTABILITY  or *)
(* FITNESS FOR A PARTICULAR PURPOSE.  See the  GNU General Public License for *)
(* more details.                                                              *)
(*                                                                            *)
(* A copy  of the  GNU General Public License is available  on the World Wide *)
(* Web at <http://www.gnu.org/copyleft/gpl.html>. You  can also obtain  it by *)
(* writing to the Free Software Foundation, Inc., 51  Franklin Street - Fifth *)
(* Floor, Boston, MA 02110-1335, USA.                                         *)
(*                                                                            *)
(******************************************************************************)

unit pasyaml;

{$IFDEF FPC}
  {$mode objfpc}{$H+}
{$ENDIF}

interface

uses
  SysUtils, DateUtils, Math, libpasyaml, container.arraylist,
  container.avltree, utils.functor;

type
  { Raised by TYamlFile.Parse when the document is not valid YAML. Line and
    Column are 1-based. }
  EYamlParseError = class(Exception)
  private
    FLine : SizeUInt;
    FColumn : SizeUInt;
  public
    constructor Create (const AMessage : String; ALine, AColumn : SizeUInt);

    property Line : SizeUInt read FLine;
    property Column : SizeUInt read FColumn;
  end;

  { Configuration YAML file }
  TYamlFile = class
  public
    type
      { Forward declarations }
      TOptionReader = class;
  private
    type
      { Config document elements types }
      TItemValueType = (
        TYPE_NONE,
        TYPE_MAP,
        TYPE_SEQUENCE,
        TYPE_SCALAR
      );

      { TOptionReader compare functor }
      TOptionReaderCompareFunctor = class
        ({$IFDEF FPC}specialize{$ENDIF} TBinaryFunctor<TOptionReader, Integer>)
      public
        function Call (AValue1, AValue2 : TOptionReader) : Integer; override;
      end;

      TItemsMap = {$IFDEF FPC}specialize{$ENDIF} TAvlTree<String,
        TOptionReader, TCompareFunctorString>;
      TItemsList = {$IFDEF FPC}specialize{$ENDIF} TArrayList<TOptionReader,
        TOptionReaderCompareFunctor>;
  public
    type
      { Reader for configuration option. Readers are owned by the TYamlFile
        that created them and stay valid until the next Parse call or until
        the file is freed. }
      TOptionReader = class
      public
        type
          { Sequence type enumerator }
          TSequenceEnumerator = class
          private
            FOption : TOptionReader;
            FPosition : Integer;

            function GetCurrent : TOptionReader;
          public
            constructor Create (AOption : TOptionReader);
            function MoveNext : Boolean;
            function GetEnumerator : TSequenceEnumerator;
            property Current : TOptionReader read GetCurrent;
          end;
      protected
        { Find element by path, return nil if it not exists }
        function Lookup (const APath : String) : TOptionReader;

        { Find direct child element by map key or sequence index }
        function Child (const AKey : String) : TOptionReader;

        function GetValue (AKey : String) : TOptionReader;
        function ParseDateTime (AValue : String) : TDateTime;
      public
        constructor Create (APathKeyDelimiter : String = '.');
        destructor Destroy; override;

        { Return TRUE if element is Map type }
        function IsMap : Boolean;

        { Return TRUE if element is Sequence type }
        function IsSequence : Boolean;

        { Return TRUE if element is Scalar type }
        function IsScalar : Boolean;

        { Return element's value as String type, empty string for non scalar
          elements }
        function AsString : String;

        { Return element's value as Integer type }
        function AsInteger : Integer;

        { Return element's value as Float type }
        function AsFloat : Double;

        { Return element's value as TDate type }
        function AsDate : TDate;

        { Return element's value as TTime type }
        function AsTime : TTime;

        { Return element's value as TDateTime type. A timestamp with a time
          zone is converted to UTC }
        function AsDateTime : TDateTime;

        { Return element's value as Sequence enumerator }
        function AsSequence : TSequenceEnumerator;

        { Return option value by path. Missing element returns an empty
          reader, neither map, sequence nor scalar }
        property Value [AKey : String] : TOptionReader read GetValue;
      private
        FValueType : TItemValueType;
        FScalar : String;
        FMap : TItemsMap;
        FSequence : TItemsList;
        FNone : TOptionReader;
        FPathKeyDelimiter : String;
      end;

      { Writer for configuration option }
      TOptionWriter = class
      public
        constructor Create;
      end;
  protected
    { Return value by key }
    function GetValue (AKey : String) : TOptionReader;

    { Create new element owned by the file }
    function CreateNode (AValueType : TItemValueType) : TOptionReader;

    { Free all document elements }
    procedure Clear;
  public
    constructor Create (APathKeyDelimiter : String = '.');
    destructor Destroy; override;

    { Parse YAML configuration from string. Only the first document of the
      stream is loaded. Raises EYamlParseError on invalid YAML, the file is
      empty after an error }
    procedure Parse (ConfigString : String);

    { Return TRUE if root element is Map type }
    function IsMap : Boolean;

    { Return TRUE if root element is Sequence type }
    function IsSequence : Boolean;

    { Return root element's value as Sequence enumerator }
    function AsSequence : TOptionReader.TSequenceEnumerator;

    { Return option value by path }
    property Value [AKey : String] : TOptionReader read GetValue;
  private
    FPathKeyDelimiter : String;
    FNodes : TItemsList;
    FNone : TOptionReader;
    FRoot : TOptionReader;
  end;

implementation

type
  { Build TYamlFile elements from libyaml parser events }
  TYamlBuilder = class
  private
    const
      ERROR_OK                                                           = 1;
      MAX_DEPTH                                                          = 512;
      MERGE_KEY                                                          = '<<';

    type
      TAnchorsMap = {$IFDEF FPC}specialize{$ENDIF} TAvlTree<String,
        TYamlFile.TOptionReader, TCompareFunctorString>;
      TReaderArray = array of TYamlFile.TOptionReader;
  private
    FFile : TYamlFile;
    FParser : yaml_parser_t;
    FAnchors : TAnchorsMap;
    FDepth : Integer;

    procedure RaiseParserError;
    procedure RaiseMarkError (const AMark : yaml_mark_t; const AMessage :
      String);
    procedure NextEvent (out AEvent : yaml_event_t);
    procedure ExpectEvent (AEventType : yaml_event_type_t; const AName :
      String);
    procedure RegisterAnchor (AAnchor : pyaml_char_t; ANode :
      TYamlFile.TOptionReader);
    function ParseNode (const AEvent : yaml_event_t) : TYamlFile.TOptionReader;
    procedure ParseSequence (ANode : TYamlFile.TOptionReader);
    procedure ParseMapping (ANode : TYamlFile.TOptionReader);
    procedure MergeMapping (ANode : TYamlFile.TOptionReader; const ASources :
      TReaderArray);
  public
    constructor Create (AFile : TYamlFile);
    destructor Destroy; override;

    { Parse AConfig and return the root element of the first document }
    function Build (const AConfig : String) : TYamlFile.TOptionReader;
  end;

var
  YamlFormatSettings : TFormatSettings;

function CharToString (AValue : pyaml_char_t) : String;
begin
  if AValue = nil then
    Exit('');
  Result := String(PAnsiChar(AValue));
end;

{ EYamlParseError }

constructor EYamlParseError.Create (const AMessage : String; ALine, AColumn :
  SizeUInt);
begin
  inherited CreateFmt('%s at line %d, column %d', [AMessage, ALine, AColumn]);
  FLine := ALine;
  FColumn := AColumn;
end;

{ TYamlBuilder }

constructor TYamlBuilder.Create (AFile : TYamlFile);
begin
  FFile := AFile;
  FAnchors := TAnchorsMap.Create;
  FDepth := 0;
end;

destructor TYamlBuilder.Destroy;
begin
  FreeAndNil(FAnchors);
  inherited Destroy;
end;

procedure TYamlBuilder.RaiseParserError;
var
  Message : String;
  Mark : yaml_mark_t;
begin
  if FParser.error = YAML_MEMORY_ERROR then
    raise EOutOfMemory.Create('libyaml: cannot allocate memory');

  Message := CharToString(pyaml_char_t(FParser.problem));
  if Message = '' then
    Message := 'invalid YAML';
  if FParser.context <> nil then
    Message := CharToString(pyaml_char_t(FParser.context)) + ' ' + Message;

  if FParser.error = YAML_READER_ERROR then
  begin
    FillChar(Mark, SizeOf(Mark), 0);
    Mark.index := FParser.problem_offset;
  end else
    Mark := FParser.problem_mark;

  RaiseMarkError(Mark, Message);
end;

procedure TYamlBuilder.RaiseMarkError (const AMark : yaml_mark_t;
  const AMessage : String);
begin
  raise EYamlParseError.Create(AMessage, AMark.line + 1, AMark.column + 1);
end;

procedure TYamlBuilder.NextEvent (out AEvent : yaml_event_t);
begin
  if yaml_parser_parse(@FParser, @AEvent) <> ERROR_OK then
    RaiseParserError;
end;

procedure TYamlBuilder.ExpectEvent (AEventType : yaml_event_type_t;
  const AName : String);
var
  Event : yaml_event_t;
begin
  NextEvent(Event);
  try
    if Event.event_type <> AEventType then
      RaiseMarkError(Event.start_mark, 'expected ' + AName);
  finally
    yaml_event_delete(@Event);
  end;
end;

procedure TYamlBuilder.RegisterAnchor (AAnchor : pyaml_char_t; ANode :
  TYamlFile.TOptionReader);
begin
  if AAnchor <> nil then
    FAnchors.Insert(CharToString(AAnchor), ANode);
end;

function TYamlBuilder.ParseNode (const AEvent : yaml_event_t) :
  TYamlFile.TOptionReader;
var
  Anchor : String;
begin
  Result := nil;
  Inc(FDepth);
  try
    if FDepth > MAX_DEPTH then
      RaiseMarkError(AEvent.start_mark, 'maximum nesting depth exceeded');

    case AEvent.event_type of
      YAML_ALIAS_EVENT :
        begin
          Anchor := CharToString(AEvent.data.alias_param.anchor);
          Result := FAnchors.SearchDefault(Anchor, nil);
          if Result = nil then
            RaiseMarkError(AEvent.start_mark, 'unknown alias "' + Anchor +
              '"');
        end;
      YAML_SCALAR_EVENT :
        begin
          Result := FFile.CreateNode(TYPE_SCALAR);
          SetString(Result.FScalar, PAnsiChar(AEvent.data.scalar.value),
            AEvent.data.scalar.length);
          RegisterAnchor(AEvent.data.scalar.anchor, Result);
        end;
      YAML_SEQUENCE_START_EVENT :
        begin
          Result := FFile.CreateNode(TYPE_SEQUENCE);
          RegisterAnchor(AEvent.data.sequence_start.anchor, Result);
          ParseSequence(Result);
        end;
      YAML_MAPPING_START_EVENT :
        begin
          Result := FFile.CreateNode(TYPE_MAP);
          RegisterAnchor(AEvent.data.mapping_start.anchor, Result);
          ParseMapping(Result);
        end;
    else
      RaiseMarkError(AEvent.start_mark, 'unexpected YAML event');
    end;
  finally
    Dec(FDepth);
  end;
end;

procedure TYamlBuilder.ParseSequence (ANode : TYamlFile.TOptionReader);
var
  Event : yaml_event_t;
begin
  repeat
    NextEvent(Event);
    try
      if Event.event_type = YAML_SEQUENCE_END_EVENT then
        Break;
      ANode.FSequence.Append(ParseNode(Event));
    finally
      yaml_event_delete(@Event);
    end;
  until False;
end;

procedure TYamlBuilder.ParseMapping (ANode : TYamlFile.TOptionReader);
var
  Event : yaml_event_t;
  Key, Value : TYamlFile.TOptionReader;
  KeyMark : yaml_mark_t;
  IsMergeKey : Boolean;
  Sources : TReaderArray;
  Index : Integer;
begin
  Sources := nil;
  repeat
    NextEvent(Event);
    try
      if Event.event_type = YAML_MAPPING_END_EVENT then
        Break;
      KeyMark := Event.start_mark;
      IsMergeKey := (Event.event_type = YAML_SCALAR_EVENT) and
        (Event.data.scalar.style = YAML_PLAIN_SCALAR_STYLE);
      Key := ParseNode(Event);
    finally
      yaml_event_delete(@Event);
    end;

    if not Key.IsScalar then
      RaiseMarkError(KeyMark, 'only scalar mapping keys are supported');
    IsMergeKey := IsMergeKey and (Key.FScalar = MERGE_KEY);

    NextEvent(Event);
    try
      Value := ParseNode(Event);
    finally
      yaml_event_delete(@Event);
    end;

    if IsMergeKey and Value.IsMap then
    begin
      SetLength(Sources, Length(Sources) + 1);
      Sources[High(Sources)] := Value;
    end else if IsMergeKey and Value.IsSequence then
    begin
      for Index := 0 to Value.FSequence.Length - 1 do
      begin
        if not Value.FSequence.Value[Index].IsMap then
          RaiseMarkError(KeyMark, 'merge key value must be a mapping or ' +
            'a sequence of mappings');
        SetLength(Sources, Length(Sources) + 1);
        Sources[High(Sources)] := Value.FSequence.Value[Index];
      end;
    end else
      ANode.FMap.Insert(Key.FScalar, Value);
  until False;

  MergeMapping(ANode, Sources);
end;

procedure TYamlBuilder.MergeMapping (ANode : TYamlFile.TOptionReader;
  const ASources : TReaderArray);
var
  Index : Integer;
  Iterator : TYamlFile.TItemsMap.TIterator;
begin
  for Index := 0 to High(ASources) do
  begin
    if ASources[Index] = ANode then
      Continue;

    Iterator := ASources[Index].FMap.FirstEntry;
    try
      while Iterator.HasValue do
      begin
        if ANode.FMap.SearchDefault(Iterator.Key, nil) = nil then
          ANode.FMap.Insert(Iterator.Key, Iterator.Value);
        Iterator.Advance;
      end;
    finally
      FreeAndNil(Iterator);
    end;
  end;
end;

function TYamlBuilder.Build (const AConfig : String) : TYamlFile.TOptionReader;
var
  Event : yaml_event_t;
begin
  Result := FFile.FNone;

  if yaml_parser_initialize(@FParser) <> ERROR_OK then
    raise EOutOfMemory.Create('libyaml: cannot initialize parser');
  try
    yaml_parser_set_input_string(@FParser, PByte(PAnsiChar(AConfig)),
      Length(AConfig));

    ExpectEvent(YAML_STREAM_START_EVENT, 'stream start');

    NextEvent(Event);
    try
      if Event.event_type = YAML_STREAM_END_EVENT then
        Exit;
      if Event.event_type <> YAML_DOCUMENT_START_EVENT then
        RaiseMarkError(Event.start_mark, 'expected document start');
    finally
      yaml_event_delete(@Event);
    end;

    NextEvent(Event);
    try
      Result := ParseNode(Event);
    finally
      yaml_event_delete(@Event);
    end;

    ExpectEvent(YAML_DOCUMENT_END_EVENT, 'document end');
  finally
    yaml_parser_delete(@FParser);
  end;
end;

{ TYamlFile.TOptionReaderCompareFunctor }

function TYamlFile.TOptionReaderCompareFunctor.Call (AValue1, AValue2 :
  TOptionReader) : Integer;
begin
  if PtrUInt(AValue1) < PtrUInt(AValue2) then
    Result := -1
  else if PtrUInt(AValue1) > PtrUInt(AValue2) then
    Result := 1
  else
    Result := 0;
end;

{ TYamlFile.TOptionReader.TSequenceEnumerator }

constructor TYamlFile.TOptionReader.TSequenceEnumerator.Create (AOption :
  TOptionReader);
begin
  FOption := AOption;
  FPosition := -1;
end;

function TYamlFile.TOptionReader.TSequenceEnumerator.GetCurrent : TOptionReader;
begin
  Result := FOption.FSequence.Value[FPosition];
end;

function TYamlFile.TOptionReader.TSequenceEnumerator.MoveNext : Boolean;
begin
  if (FOption = nil) or (FOption.FValueType <> TYPE_SEQUENCE) then
    Exit(False);

  Inc(FPosition);
  Result := FPosition < FOption.FSequence.Length;
end;

function TYamlFile.TOptionReader.TSequenceEnumerator.GetEnumerator :
  TSequenceEnumerator;
begin
  Result := Self;
end;

{ TYamlFile.TOptionReader }

constructor TYamlFile.TOptionReader.Create (APathKeyDelimiter : String);
begin
  FValueType := TYPE_NONE;
  FPathKeyDelimiter := APathKeyDelimiter;
  FNone := nil;
  FMap := nil;
  FSequence := nil;
end;

destructor TYamlFile.TOptionReader.Destroy;
begin
  FreeAndNil(FMap);
  FreeAndNil(FSequence);
  inherited Destroy;
end;

function TYamlFile.TOptionReader.Child (const AKey : String) : TOptionReader;
var
  Index : Integer;
begin
  Result := nil;
  case FValueType of
    TYPE_MAP :
      Result := FMap.SearchDefault(AKey, nil);
    TYPE_SEQUENCE :
      if TryStrToInt(AKey, Index) and (Index >= 0) and
        (Index < FSequence.Length) then
        Result := FSequence.Value[Index];
  end;
end;

function TYamlFile.TOptionReader.Lookup (const APath : String) :
  TOptionReader;
var
  DelimiterPos : Integer;
  Node : TOptionReader;
begin
  Result := Child(APath);
  if (Result <> nil) or (FPathKeyDelimiter = '') then
    Exit;

  DelimiterPos := Pos(FPathKeyDelimiter, APath);
  while DelimiterPos > 0 do
  begin
    Node := Child(Copy(APath, 1, DelimiterPos - 1));
    if Node <> nil then
    begin
      Result := Node.Lookup(Copy(APath, DelimiterPos +
        Length(FPathKeyDelimiter), MaxInt));
      if Result <> nil then
        Exit;
    end;
    DelimiterPos := Pos(FPathKeyDelimiter, APath, DelimiterPos +
      Length(FPathKeyDelimiter));
  end;
end;

function TYamlFile.TOptionReader.GetValue (AKey : String) : TOptionReader;
begin
  Result := Lookup(AKey);
  if Result = nil then
  begin
    if FNone <> nil then
      Result := FNone
    else
      Result := Self;
  end;
end;

function TYamlFile.TOptionReader.ParseDateTime (AValue : String) : TDateTime;
var
  Position : Integer;

  function Fail : EConvertError;
  begin
    Result := EConvertError.CreateFmt('"%s" is not a valid YAML timestamp',
      [AValue]);
  end;

  function IsDigit : Boolean;
  begin
    Result := (Position <= Length(AValue)) and
      (AValue[Position] in ['0'..'9']);
  end;

  function ReadNumber (AMinDigits, AMaxDigits : Integer) : Integer;
  var
    Count : Integer;
  begin
    Result := 0;
    Count := 0;
    while IsDigit and (Count < AMaxDigits) do
    begin
      Result := Result * 10 + Ord(AValue[Position]) - Ord('0');
      Inc(Position);
      Inc(Count);
    end;
    if Count < AMinDigits then
      raise Fail;
  end;

  procedure Expect (AChar : Char);
  begin
    if (Position > Length(AValue)) or (AValue[Position] <> AChar) then
      raise Fail;
    Inc(Position);
  end;

  procedure SkipSpaces;
  begin
    while (Position <= Length(AValue)) and (AValue[Position] in [' ', #9]) do
      Inc(Position);
  end;

var
  Year, Month, Day, Hour, Minute, Second, MilliSecond : Integer;
  ZoneHour, ZoneMinute, Digits, Sign : Integer;
  Time : TDateTime;
begin
  AValue := Trim(AValue);
  Position := 1;

  Year := ReadNumber(4, 4);
  Expect('-');
  Month := ReadNumber(1, 2);
  Expect('-');
  Day := ReadNumber(1, 2);

  if not TryEncodeDate(Year, Month, Day, Result) then
    raise Fail;
  if Position > Length(AValue) then
    Exit;

  if AValue[Position] in ['T', 't'] then
    Inc(Position)
  else if AValue[Position] in [' ', #9] then
    SkipSpaces
  else
    raise Fail;

  Hour := ReadNumber(1, 2);
  Expect(':');
  Minute := ReadNumber(2, 2);
  Expect(':');
  Second := ReadNumber(2, 2);

  MilliSecond := 0;
  if (Position <= Length(AValue)) and (AValue[Position] = '.') then
  begin
    Inc(Position);
    Digits := 0;
    while IsDigit do
    begin
      if Digits < 3 then
        MilliSecond := MilliSecond * 10 + Ord(AValue[Position]) - Ord('0');
      Inc(Digits);
      Inc(Position);
    end;
    if Digits = 0 then
      raise Fail;
    while Digits < 3 do
    begin
      MilliSecond := MilliSecond * 10;
      Inc(Digits);
    end;
  end;

  if not TryEncodeTime(Hour, Minute, Second, MilliSecond, Time) then
    raise Fail;
  Result := Result + Time;

  SkipSpaces;
  if Position > Length(AValue) then
    Exit;

  if AValue[Position] = 'Z' then
  begin
    Inc(Position);
  end else if AValue[Position] in ['+', '-'] then
  begin
    if AValue[Position] = '-' then
      Sign := -1
    else
      Sign := 1;
    Inc(Position);
    ZoneHour := ReadNumber(1, 2);
    ZoneMinute := 0;
    if (Position <= Length(AValue)) and (AValue[Position] = ':') then
    begin
      Inc(Position);
      ZoneMinute := ReadNumber(2, 2);
    end;
    if (ZoneHour > 23) or (ZoneMinute > 59) then
      raise Fail;
    Result := IncMinute(Result, -Sign * (ZoneHour * 60 + ZoneMinute));
  end else
    raise Fail;

  if Position <= Length(AValue) then
    raise Fail;
end;

function TYamlFile.TOptionReader.IsMap : Boolean;
begin
  Result := (FValueType = TYPE_MAP);
end;

function TYamlFile.TOptionReader.IsSequence : Boolean;
begin
  Result := (FValueType = TYPE_SEQUENCE);
end;

function TYamlFile.TOptionReader.IsScalar : Boolean;
begin
  Result := (FValueType = TYPE_SCALAR);
end;

function TYamlFile.TOptionReader.AsString : String;
begin
  if FValueType = TYPE_SCALAR then
    Result := FScalar
  else
    Result := '';
end;

function TYamlFile.TOptionReader.AsInteger : Integer;
begin
  Result := StrToInt(AsString);
end;

function TYamlFile.TOptionReader.AsFloat : Double;
var
  Text : String;
begin
  Text := LowerCase(AsString);
  if (Text = '.inf') or (Text = '+.inf') then
    Exit(Infinity);
  if Text = '-.inf' then
    Exit(NegInfinity);
  if Text = '.nan' then
    Exit(NaN);
  Result := StrToFloat(Text, YamlFormatSettings);
end;

function TYamlFile.TOptionReader.AsDateTime : TDateTime;
begin
  Result := ParseDateTime(AsString);
end;

function TYamlFile.TOptionReader.AsDate : TDate;
begin
  Result := DateOf(ParseDateTime(AsString));
end;

function TYamlFile.TOptionReader.AsTime : TTime;
begin
  Result := TimeOf(ParseDateTime(AsString));
end;

function TYamlFile.TOptionReader.AsSequence : TSequenceEnumerator;
begin
  Result := TSequenceEnumerator.Create(Self);
end;

{ TYamlFile.TOptionWriter }

constructor TYamlFile.TOptionWriter.Create;
begin
  inherited Create;
end;

{ TYamlFile }

constructor TYamlFile.Create (APathKeyDelimiter : String);
begin
  FPathKeyDelimiter := APathKeyDelimiter;
  FNodes := TItemsList.Create;
  FNone := TOptionReader.Create(FPathKeyDelimiter);
  FRoot := FNone;
end;

destructor TYamlFile.Destroy;
begin
  Clear;
  FreeAndNil(FNodes);
  FreeAndNil(FNone);
  inherited Destroy;
end;

function TYamlFile.CreateNode (AValueType : TItemValueType) : TOptionReader;
begin
  Result := TOptionReader.Create(FPathKeyDelimiter);
  try
    Result.FNone := FNone;
    Result.FValueType := AValueType;
    case AValueType of
      TYPE_MAP : Result.FMap := TItemsMap.Create;
      TYPE_SEQUENCE : Result.FSequence := TItemsList.Create;
    end;
    FNodes.Append(Result);
  except
    Result.Free;
    raise;
  end;
end;

procedure TYamlFile.Clear;
var
  Index : Integer;
begin
  FRoot := FNone;
  for Index := 0 to FNodes.Length - 1 do
    FNodes.Value[Index].Free;
  FNodes.Clear;
end;

procedure TYamlFile.Parse (ConfigString : String);
var
  Builder : TYamlBuilder;
begin
  Clear;
  Builder := TYamlBuilder.Create(Self);
  try
    try
      FRoot := Builder.Build(ConfigString);
    except
      Clear;
      raise;
    end;
  finally
    FreeAndNil(Builder);
  end;
end;

function TYamlFile.GetValue (AKey : String) : TOptionReader;
begin
  Result := FRoot.GetValue(AKey);
end;

function TYamlFile.IsMap : Boolean;
begin
  Result := FRoot.IsMap;
end;

function TYamlFile.IsSequence : Boolean;
begin
  Result := FRoot.IsSequence;
end;

function TYamlFile.AsSequence : TOptionReader.TSequenceEnumerator;
begin
  Result := FRoot.AsSequence;
end;

initialization
  YamlFormatSettings := DefaultFormatSettings;
  YamlFormatSettings.DecimalSeparator := '.';
  YamlFormatSettings.ThousandSeparator := ',';
end.
