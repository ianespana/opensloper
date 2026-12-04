{
  OpenSloper - parametric sewing pattern drafting
  Copyright (C) 2026 The OpenSloper authors

  This program is free software: you can redistribute it and/or modify
  it under the terms of the GNU General Public License as published by
  the Free Software Foundation, either version 3 of the License, or
  (at your option) any later version.

  This program is distributed in the hope that it will be useful,
  but WITHOUT ANY WARRANTY; without even the implied warranty of
  MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
  GNU General Public License for more details.

  You should have received a copy of the GNU General Public License
  along with this program.  If not, see <https://www.gnu.org/licenses/>.
}

// Tour files (.tour.json): a guided tour of the Design app, as data. Each step
// says something, points at a named tool, tab, field or object, waits for the
// user to do something, and lists the API calls Show me makes. Loading checks
// the file's shape only; the names of tools, tabs and rows are checked by the
// tour runner, and the methods by the API's allowlist. Described in the design
// under Tours. No LCL dependency.
unit Sloper.Core.Tour;

{$mode ObjFPC}{$H+}

interface

uses
  SysUtils, fpjson, Sloper.Core.Units;

const
  TOUR_FORMAT = 'tour';
  TOUR_VERSION = 1;
  TOUR_EXTENSION = '.tour.json';

  // Limits on what a tour file may hold, so a file made to cannot make the
  // app slow or its bubble unreadable
  TOUR_MAX_STEPS = 500;
  TOUR_MAX_CALLS = 200;
  TOUR_MAX_NAMES = 200;
  TOUR_MAX_TEXT = 2000;
  TOUR_MAX_LINE = 200;

type
  // What a bubble points at
  TTourTargetKind = (ttNone, ttTool, ttCommand, ttTab, ttProperty, ttDrawAs, ttObject);

  TTourTarget = record
    Kind: TTourTargetKind;
    // The tool, command, tab, row or object; empty for ttNone and ttDrawAs
    Name: string;
  end;

  // What ends a step
  TTourWaitKind = (twNext, twTool, twTab, twSelect, twObjects, twVariables, twMaterials);
  // How objects are compared with the reference: all also compares formulas
  TTourMatch = (tmAll, tmKind);

  TTourWait = record
    Kind: TTourWaitKind;
    // The tool or tab, for twTool and twTab
    Name: string;
    // The objects, variables or materials, for the others but twNext
    Names: TStringArray;
    Match: TTourMatch;
  end;

  // One Automation API call Show me makes
  TTourCall = record
    Method: string;
    // Owned by the tour; nil for a call with no parameters
    Params: TJSONObject;
  end;
  TTourCallArray = array of TTourCall;

  TTourStep = record
    Id: string;
    Say: string;
    Point: TTourTarget;
    Wait: TTourWait;
    Calls: TTourCallArray;
  end;
  TTourStepArray = array of TTourStep;

  TTour = class
  private
    procedure FreeParams;
  public
    Title: string;
    Description: string;
    Units: TMeasureUnit;
    // The tutorial page it follows, under docs/, as tutorials/tote-bag.md
    Tutorial: string;
    Steps: TTourStepArray;
    destructor Destroy; override;
    procedure Clear;
    function LoadFromText(const Text: string; out ErrorMessage: string): boolean;
    function LoadFromFile(const FileName: string; out ErrorMessage: string): boolean;
    function SaveToText: string;
    // The step with this ID, or -1
    function IndexOfStep(const Id: string): integer;
  end;

const
  TOUR_TARGET_NAMES: array[TTourTargetKind] of string = ('', 'tool', 'command', 'tab', 'property', 'drawAs', 'object');
  TOUR_WAIT_NAMES: array[TTourWaitKind] of string = ('', 'tool', 'tab', 'select', 'objects', 'variables', 'materials');
  TOUR_MATCH_NAMES: array[TTourMatch] of string = ('all', 'kind');

// A step's point and wait as the file writes them; nil for none
function TourTargetToJSON(const Target: TTourTarget): TJSONObject;
function TourWaitToJSON(const Wait: TTourWait): TJSONObject;

// Whether Path is a page of the user guide a tour may link to: relative,
// with / between folders, letters, digits, - and _ only, ending in .md
function IsTourTutorialPath(const Path: string): boolean;

resourcestring
  rsTourWrongFormat = 'This is not a tour file';
  rsTourNewer = 'This tour is version %d; this version of OpenSloper reads tours up to version %d';
  rsTourUnknownMember = 'The tour has an unknown member "%s"';
  rsTourBadMember = 'The tour''s "%s" is not valid';
  rsTourNoSteps = 'The tour has no steps';
  rsTourTooMany = 'The tour has more than %d %s';
  rsTourStepUnknownMember = 'Step %d has an unknown member "%s"';
  rsTourStepBad = 'Step %d''s "%s" is not valid';
  rsTourStepRepeatedId = 'Step %d has the same id as an earlier step: "%s"';
  rsTourStepOneTarget = 'Step %d''s "%s" must have exactly one member';
  rsTourStepCall = 'Step %d''s call %d is not valid';
  rsTourStepsWord = 'steps';
  rsTourCallsWord = 'calls in a step';
  rsTourNamesWord = 'names in a wait';

implementation

uses
  Sloper.Core.JSON, Sloper.Core.Names;

const
  TOUR_MEMBERS: array[0..6] of string = ('format', 'version', 'units', 'title', 'description', 'tutorial', 'steps');
  STEP_MEMBERS: array[0..4] of string = ('id', 'say', 'point', 'wait', 'do');
  CALL_MEMBERS: array[0..1] of string = ('method', 'params');

function IsMember(const Name: string; const Members: array of string): boolean;
var
  Candidate: string;
begin
  for Candidate in Members do
    if Candidate = Name then
      Exit(True);
  Result := False;
end;

// Plain text of at most MaxLength characters, with no control characters
// but line ends
function IsPlainText(const Text: string; MaxLength: integer; Lines: boolean): boolean;
var
  Character: char;
begin
  if (Text = '') or (Length(UTF8Decode(Text)) > MaxLength) then
    Exit(False);
  for Character in Text do
    if (Character < ' ') and not (Lines and (Character = #10)) then
      Exit(False);
  Result := True;
end;

function IsTourTutorialPath(const Path: string): boolean;
var
  Part: string;
  Character: char;
begin
  if (Length(Path) > TOUR_MAX_LINE) or not Path.EndsWith('.md') then
    Exit(False);
  for Part in Copy(Path, 1, Length(Path) - 3).Split(['/']) do
  begin
    if Part = '' then
      Exit(False);
    for Character in Part do
      if not (Character in ['a'..'z', 'A'..'Z', '0'..'9', '-', '_']) then
        Exit(False);
  end;
  Result := True;
end;

// A step's id: letters, digits, - and _
function IsStepId(const Id: string): boolean;
var
  Character: char;
begin
  if (Id = '') or (Length(Id) > TOUR_MAX_LINE) then
    Exit(False);
  for Character in Id do
    if not (Character in ['a'..'z', 'A'..'Z', '0'..'9', '-', '_']) then
      Exit(False);
  Result := True;
end;

// An API method's name: lower case letters and _
function IsMethodName(const Name: string): boolean;
var
  Character: char;
begin
  if (Name = '') or (Length(Name) > TOUR_MAX_LINE) then
    Exit(False);
  for Character in Name do
    if not (Character in ['a'..'z', '_']) then
      Exit(False);
  Result := True;
end;

destructor TTour.Destroy;
begin
  FreeParams;
  inherited Destroy;
end;

procedure TTour.FreeParams;
var
  Step, Call: integer;
begin
  for Step := 0 to High(Steps) do
    for Call := 0 to High(Steps[Step].Calls) do
      FreeAndNil(Steps[Step].Calls[Call].Params);
end;

procedure TTour.Clear;
begin
  FreeParams;
  Title := '';
  Description := '';
  Units := muMillimetre;
  Tutorial := '';
  Steps := nil;
end;

function TTour.IndexOfStep(const Id: string): integer;
begin
  for Result := 0 to High(Steps) do
    if Steps[Result].Id = Id then
      Exit;
  Result := -1;
end;

function TTour.LoadFromText(const Text: string; out ErrorMessage: string): boolean;
var
  Root: TJSONObject;
  Data: TJSONData;
  TextValue: string;
  Version, Index: integer;
  Step: TTourStep;

  function Fail(const Msg: string): boolean;
  begin
    ErrorMessage := Msg;
    Step.Calls := nil;
    Clear;
    Result := False;
  end;

  // The tour's own text member, if any; False when it is there but not text
  function ReadText(const Name: string; MaxLength: integer; out Value: string): boolean;
  begin
    Value := '';
    if not Assigned(Root.Find(Name)) then
      Exit(True);
    Result := GetJSONString(Root, Name, Value) and IsPlainText(Value, MaxLength, False);
  end;

  // A list of names; Names are object or variable names unless AnyText
  function ReadNames(Data: TJSONData; AnyText: boolean; out Names: TStringArray; out Error: string): boolean;
  var
    Item: integer;
    Name: string;
  begin
    Names := nil;
    Error := '';
    if (Data.JSONType <> jtArray) or (Data.Count = 0) then
      Exit(False);
    if Data.Count > TOUR_MAX_NAMES then
    begin
      Error := Format(rsTourTooMany, [TOUR_MAX_NAMES, rsTourNamesWord]);
      Exit(False);
    end;
    for Item := 0 to Data.Count - 1 do
    begin
      if Data.Items[Item].JSONType <> jtString then
        Exit(False);
      Name := Data.Items[Item].AsString;
      if AnyText then
      begin
        if not IsPlainText(Name, TOUR_MAX_LINE, False) then
          Exit(False);
      end
      else if not IsValidName(Name) then
        Exit(False);
      Insert(Name, Names, Length(Names));
    end;
    Result := True;
  end;

  // A step's point: one member naming the target
  function ReadPoint(Number: integer; Data: TJSONData; out Target: TTourTarget): boolean;
  var
    Kind: TTourTargetKind;
    Value: TJSONData;
  begin
    Target := Default(TTourTarget);
    if (Data.JSONType <> jtObject) or (Data.Count <> 1) then
      Exit(Fail(Format(rsTourStepOneTarget, [Number, 'point'])));
    for Kind := Succ(ttNone) to High(TTourTargetKind) do
      if TJSONObject(Data).Names[0] = TOUR_TARGET_NAMES[Kind] then
      begin
        Value := Data.Items[0];
        Target.Kind := Kind;
        if Kind = ttDrawAs then
        begin
          if (Value.JSONType <> jtBoolean) or not Value.AsBoolean then
            Exit(Fail(Format(rsTourStepBad, [Number, 'point'])));
          Exit(True);
        end;
        if Value.JSONType <> jtString then
          Exit(Fail(Format(rsTourStepBad, [Number, 'point'])));
        Target.Name := Value.AsString;
        if (Kind = ttObject) and not IsValidName(Target.Name) then
          Exit(Fail(Format(rsTourStepBad, [Number, 'point'])));
        if (Kind <> ttObject) and not IsStepId(Target.Name) then
          Exit(Fail(Format(rsTourStepBad, [Number, 'point'])));
        Exit(True);
      end;
    Result := Fail(Format(rsTourStepBad, [Number, 'point']));
  end;

  // A step's wait: one member saying what ends it, and match with a list
  function ReadWait(Number: integer; Data: TJSONData; out Wait: TTourWait): boolean;
  var
    Obj: TJSONObject;
    Kind: TTourWaitKind;
    Match: TTourMatch;
    Name, MatchName, Error: string;
    Member: integer;
    Found: boolean;
  begin
    Wait := Default(TTourWait);
    if Data.JSONType <> jtObject then
      Exit(Fail(Format(rsTourStepBad, [Number, 'wait'])));
    Obj := TJSONObject(Data);
    Found := False;
    for Member := 0 to Obj.Count - 1 do
    begin
      Name := Obj.Names[Member];
      if Name = 'match' then
        Continue;
      if Found then
        Exit(Fail(Format(rsTourStepOneTarget, [Number, 'wait'])));
      for Kind := Succ(twNext) to High(TTourWaitKind) do
        if Name = TOUR_WAIT_NAMES[Kind] then
        begin
          Wait.Kind := Kind;
          Found := True;
        end;
      if not Found then
        Exit(Fail(Format(rsTourStepBad, [Number, 'wait'])));
      if Wait.Kind in [twTool, twTab] then
      begin
        if not GetJSONString(Obj, Name, Wait.Name) or not IsStepId(Wait.Name) then
          Exit(Fail(Format(rsTourStepBad, [Number, 'wait'])));
      end
      else if not ReadNames(Obj.Items[Member], Wait.Kind = twMaterials, Wait.Names, Error) then
      begin
        if Error <> '' then
          Exit(Fail(Error));
        Exit(Fail(Format(rsTourStepBad, [Number, 'wait'])));
      end;
    end;
    if not Found then
      Exit(Fail(Format(rsTourStepOneTarget, [Number, 'wait'])));
    if Assigned(Obj.Find('match')) then
    begin
      // Only what is compared with the reference has a match
      if not (Wait.Kind in [twObjects, twVariables, twMaterials]) or not GetJSONString(Obj, 'match', MatchName) then
        Exit(Fail(Format(rsTourStepBad, [Number, 'wait'])));
      Found := False;
      for Match := Low(TTourMatch) to High(TTourMatch) do
        if MatchName = TOUR_MATCH_NAMES[Match] then
        begin
          Wait.Match := Match;
          Found := True;
        end;
      if not Found then
        Exit(Fail(Format(rsTourStepBad, [Number, 'wait'])));
    end;
    Result := True;
  end;

  function ReadCalls(Number: integer; Data: TJSONData; out Calls: TTourCallArray): boolean;
  var
    Item, Member: integer;
    Obj: TJSONObject;
    Call: TTourCall;
    Params: TJSONData;
  begin
    Calls := nil;
    if (Data.JSONType <> jtArray) or (Data.Count = 0) then
      Exit(Fail(Format(rsTourStepBad, [Number, 'do'])));
    if Data.Count > TOUR_MAX_CALLS then
      Exit(Fail(Format(rsTourTooMany, [TOUR_MAX_CALLS, rsTourCallsWord])));
    for Item := 0 to Data.Count - 1 do
    begin
      if Data.Items[Item].JSONType <> jtObject then
        Exit(Fail(Format(rsTourStepCall, [Number, Item + 1])));
      Obj := TJSONObject(Data.Items[Item]);
      for Member := 0 to Obj.Count - 1 do
        if not IsMember(Obj.Names[Member], CALL_MEMBERS) then
          Exit(Fail(Format(rsTourStepCall, [Number, Item + 1])));
      Call := Default(TTourCall);
      if not GetJSONString(Obj, 'method', Call.Method) or not IsMethodName(Call.Method) then
        Exit(Fail(Format(rsTourStepCall, [Number, Item + 1])));
      Params := Obj.Find('params');
      if Assigned(Params) then
      begin
        if Params.JSONType <> jtObject then
          Exit(Fail(Format(rsTourStepCall, [Number, Item + 1])));
        Call.Params := TJSONObject(Params.Clone);
      end;
      Insert(Call, Calls, Length(Calls));
    end;
    Result := True;
  end;

  // Reads step Number (from 1) into Step, whose calls the tour then owns
  function ReadStep(Number: integer; Data: TJSONData): boolean;
  var
    Obj: TJSONObject;
    Member: integer;
    Item: TJSONData;
    Calls: TTourCallArray;
  begin
    Step := Default(TTourStep);
    if Data.JSONType <> jtObject then
      Exit(Fail(Format(rsTourStepBad, [Number, 'steps'])));
    Obj := TJSONObject(Data);
    for Member := 0 to Obj.Count - 1 do
      if not IsMember(Obj.Names[Member], STEP_MEMBERS) then
        Exit(Fail(Format(rsTourStepUnknownMember, [Number, Obj.Names[Member]])));
    if not GetJSONString(Obj, 'id', Step.Id) or not IsStepId(Step.Id) then
      Exit(Fail(Format(rsTourStepBad, [Number, 'id'])));
    if IndexOfStep(Step.Id) >= 0 then
      Exit(Fail(Format(rsTourStepRepeatedId, [Number, Step.Id])));
    if not GetJSONString(Obj, 'say', Step.Say) or not IsPlainText(Step.Say, TOUR_MAX_TEXT, True) then
      Exit(Fail(Format(rsTourStepBad, [Number, 'say'])));
    Item := Obj.Find('point');
    if Assigned(Item) and not ReadPoint(Number, Item, Step.Point) then
      Exit(False);
    Item := Obj.Find('wait');
    if Assigned(Item) and not ReadWait(Number, Item, Step.Wait) then
      Exit(False);
    Item := Obj.Find('do');
    if Assigned(Item) then
    begin
      // The step is not in Steps yet, so its calls are freed here on failure
      if not ReadCalls(Number, Item, Calls) then
      begin
        for Member := 0 to High(Calls) do
          FreeAndNil(Calls[Member].Params);
        Exit(False);
      end;
      Step.Calls := Calls;
    end;
    Insert(Step, Steps, Length(Steps));
    Result := True;
  end;

begin
  Clear;
  ErrorMessage := '';
  Step := Default(TTourStep);
  if not ParseJSONObject(Text, Root, ErrorMessage) then
    Exit(False);
  try
    if not GetJSONString(Root, 'format', TextValue) or (TextValue <> TOUR_FORMAT) or not GetJSONInteger(Root, 'version', Version) or
      (Version < 1) then
      Exit(Fail(rsTourWrongFormat));
    if Version > TOUR_VERSION then
      Exit(Fail(Format(rsTourNewer, [Version, TOUR_VERSION])));
    for Index := 0 to Root.Count - 1 do
      if not IsMember(Root.Names[Index], TOUR_MEMBERS) then
        Exit(Fail(Format(rsTourUnknownMember, [Root.Names[Index]])));
    if not GetJSONString(Root, 'units', TextValue) or not MeasureUnitFromName(TextValue, Units) or
      (TextValue <> MEASURE_UNIT_NAMES[Units]) then
      Exit(Fail(Format(rsTourBadMember, ['units'])));
    if not GetJSONString(Root, 'title', Title) or not IsPlainText(Title, TOUR_MAX_LINE, False) then
      Exit(Fail(Format(rsTourBadMember, ['title'])));
    if not ReadText('description', TOUR_MAX_TEXT, Description) then
      Exit(Fail(Format(rsTourBadMember, ['description'])));
    if Assigned(Root.Find('tutorial')) and (not GetJSONString(Root, 'tutorial', Tutorial) or not IsTourTutorialPath(Tutorial)) then
      Exit(Fail(Format(rsTourBadMember, ['tutorial'])));
    Data := Root.Find('steps');
    if not Assigned(Data) or (Data.JSONType <> jtArray) then
      Exit(Fail(Format(rsTourBadMember, ['steps'])));
    if Data.Count = 0 then
      Exit(Fail(rsTourNoSteps));
    if Data.Count > TOUR_MAX_STEPS then
      Exit(Fail(Format(rsTourTooMany, [TOUR_MAX_STEPS, rsTourStepsWord])));
    for Index := 0 to Data.Count - 1 do
      if not ReadStep(Index + 1, Data.Items[Index]) then
        Exit(False);
    Result := True;
  finally
    FreeAndNil(Root);
  end;
end;

function TTour.LoadFromFile(const FileName: string; out ErrorMessage: string): boolean;
var
  Text: string;
begin
  Clear;
  Result := ReadTextFile(FileName, Text, ErrorMessage) and LoadFromText(Text, ErrorMessage);
end;

function TourTargetToJSON(const Target: TTourTarget): TJSONObject;
begin
  case Target.Kind of
    ttNone: Result := nil;
    ttDrawAs: Result := TJSONObject.Create([TOUR_TARGET_NAMES[ttDrawAs], True]);
    else
      Result := TJSONObject.Create([TOUR_TARGET_NAMES[Target.Kind], Target.Name]);
  end;
end;

function TourWaitToJSON(const Wait: TTourWait): TJSONObject;
var
  NameList: TJSONArray;
  Name: string;
begin
  case Wait.Kind of
    twNext: Result := nil;
    twTool, twTab: Result := TJSONObject.Create([TOUR_WAIT_NAMES[Wait.Kind], Wait.Name]);
    else
    begin
      NameList := TJSONArray.Create;
      for Name in Wait.Names do
        NameList.Add(Name);
      Result := TJSONObject.Create([TOUR_WAIT_NAMES[Wait.Kind], NameList]);
      if Wait.Match <> tmAll then
        Result.Add('match', TOUR_MATCH_NAMES[Wait.Match]);
    end;
  end;
end;

function TTour.SaveToText: string;
var
  Root, StepObj, Item: TJSONObject;
  StepList, CallList: TJSONArray;
  Step: TTourStep;
  Call: TTourCall;
begin
  Root := TJSONObject.Create;
  try
    Root.Add('format', TOUR_FORMAT);
    Root.Add('version', TOUR_VERSION);
    Root.Add('units', MEASURE_UNIT_NAMES[Units]);
    Root.Add('title', Title);
    if Description <> '' then
      Root.Add('description', Description);
    if Tutorial <> '' then
      Root.Add('tutorial', Tutorial);
    StepList := TJSONArray.Create;
    Root.Add('steps', StepList);
    for Step in Steps do
    begin
      StepObj := TJSONObject.Create(['id', Step.Id, 'say', Step.Say]);
      StepList.Add(StepObj);
      if Step.Point.Kind <> ttNone then
        StepObj.Add('point', TourTargetToJSON(Step.Point));
      if Step.Wait.Kind <> twNext then
        StepObj.Add('wait', TourWaitToJSON(Step.Wait));
      if Length(Step.Calls) > 0 then
      begin
        CallList := TJSONArray.Create;
        StepObj.Add('do', CallList);
        for Call in Step.Calls do
        begin
          Item := TJSONObject.Create(['method', Call.Method]);
          if Assigned(Call.Params) then
            Item.Add('params', Call.Params.Clone);
          CallList.Add(Item);
        end;
      end;
    end;
    Result := JSONToText(Root);
  finally
    FreeAndNil(Root);
  end;
end;

end.
