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

// Runs a guided tour: which step it is at, whether the user has done what the
// step asks, and Show me. What a step expects is never written twice: the
// runner keeps two hidden reference patterns, made by the tour's own calls up
// to the step and through it, and compares the user's objects with them by
// name. The calls are made by a TTourCaller the API layer gives, so this unit
// needs no API. Both editors use it. No LCL dependency.
unit Sloper.Editor.Tour;

{$mode ObjFPC}{$H+}

interface

uses
  SysUtils, Classes, fpjson, Sloper.Core.Tour, Sloper.Core.Pattern, Sloper.Document.PatternDocument;

type
  // Makes one of a tour's calls on a document, refusing methods a tour may
  // not call. False, with the reason, when it is refused or fails
  TTourCaller = class
  public
    function Call(Document: TPatternDocument; const Method: string; Params: TJSONObject;
      out ErrorMessage: string): boolean; virtual; abstract;
  end;

  // What the window shows, which the runner cannot see for itself
  TTourUIState = record
    // The canvas tool, as CANVAS_TOOL_NAMES names it
    Tool: string;
    // The side panel's tab shown
    Tab: string;
    // The selected objects' keys
    Selection: TStringArray;
  end;

  TTourStatus = (
    tsWaiting,   // not done yet; for a step with no wait, until Next
    tsDone,      // done: the step can go on
    tsDiffers);  // what the step makes is there but not as the tour makes it

  TTourCheck = record
    Status: TTourStatus;
    // For tsDiffers, what differs, such as "B's base should be A, not C"
    Message: string;
  end;

  TTourRunner = class
  private
    FTour: TTour;
    FCaller: TTourCaller;
    FStepIndex: integer;
    // The tour's own pattern before the step and after it
    FBefore, FAfter: TPatternDocument;
    function NewReference: TPatternDocument;
    function RunStep(Document: TPatternDocument; Index: integer; out ErrorMessage: string): boolean;
    function CheckObjects(Pattern: TPattern; const Wait: TTourWait; out Check: TTourCheck): boolean;
    function CheckVariables(Pattern: TPattern; const Wait: TTourWait; out Check: TTourCheck): boolean;
    function CheckMaterials(Pattern: TPattern; const Wait: TTourWait; out Check: TTourCheck): boolean;
    function GetStep: TTourStep;
    function GetReference: TPattern;
  public
    // Owns neither the tour nor the caller
    constructor Create(ATour: TTour; ACaller: TTourCaller);
    destructor Destroy; override;
    // Goes to step Index, making the references again. False, with the reason,
    // when a call of the tour's own fails, which a test of every tour prevents
    function GoToStep(Index: integer; out ErrorMessage: string): boolean;
    // The next step, carrying the references on rather than making them again
    function Next(out ErrorMessage: string): boolean;
    function IsLastStep: boolean;
    // Whether the user has done what the step asks
    function Check(Document: TPatternDocument; const UI: TTourUIState): TTourCheck;
    // Whether the user's pattern has what the step needs: every object,
    // variable and material the tour has made before it, of the same kind
    function MatchesBefore(Document: TPatternDocument; out ErrorMessage: string): boolean;
    // Show me: the step's calls on the user's pattern
    function ShowMe(Document: TPatternDocument; out ErrorMessage: string): boolean;
    // The calls of every step before Index, on a new pattern in Document, for
    // Back and Start from step
    function Replay(Document: TPatternDocument; Index: integer; out ErrorMessage: string): boolean;
    property Tour: TTour read FTour;
    property StepIndex: integer read FStepIndex;
    property Step: TTourStep read GetStep;
    // The tour's own pattern after the step
    property Reference: TPattern read GetReference;
  end;

const
  // The side panel's tabs a tour may name, as both editors name them
  TOUR_TAB_NAMES: array[0..7] of string = ('properties', 'objects', 'garment', 'variables', 'measurements', 'materials',
    'features', 'problems');

// Whether every tool, tab and command the tour names is one the editors have,
// and every object, variable and material a step waits for is made by the
// tour's own calls by then. Rows of the Properties tab depend on the object,
// so the front end checks them when it shows the step
function CheckTourNames(ATour: TTour; Caller: TTourCaller; out ErrorMessage: string): boolean;

resourcestring
  rsTourCallFailed = 'Step "%s" could not be done: %s';
  rsTourNoStep = 'The tour has no step %d';
  rsTourDiffType = '%s should be: %s (it is: %s)';
  rsTourDiffMember = '%s''s %s should be %s, not %s';
  rsTourNothing = 'nothing';
  rsTourMissing = '%s is not in the pattern: start from this step again, or undo what changed it';
  rsTourDiffersBefore = '%s is not as the tour left it: start from this step again';
  rsTourUnknownTool = 'Step "%s" names a tool there is not: %s';
  rsTourUnknownTab = 'Step "%s" names a tab there is not: %s';
  rsTourUnknownCommand = 'Step "%s" names a command there is not: %s';
  rsTourNotMade = 'Step "%s" waits for %s, which the tour''s calls do not make';
  rsTourWaitsForNext = 'Step "%s" has no wait but its calls change the pattern, so Next would skip them';

implementation

uses
  Sloper.Core.Units, Sloper.Core.JSON, Sloper.Core.Names, Sloper.Core.Evaluator, Sloper.Core.Draft,
  Sloper.Core.Variables, Sloper.Core.Materials, Sloper.Core.PatternFile, Sloper.Core.OperationInfo, Sloper.Editor.Tools,
  Sloper.Core.Transform, Sloper.Editor.SelectionEdits, Sloper.Editor.TransformPlace, Sloper.Editor.PieceView;

const
  // The commands besides the selection's, transforms and piece views
  OTHER_COMMANDS: array[0..2] of string = ('suggestSeams', 'convertUnits', 'newPattern');

type
  // A member of an object, as a line of text with IDs as names
  TShapeLine = record
    // As the file names the member, with places in lists: path[2].edge
    Path: string;
    // Without places, to show and to look up: path[].edge
    Member: string;
    Value: string;
    // Compared also when the step matches only the kind
    Structural: boolean;
  end;
  TShapeLines = array of TShapeLine;

function InNames(const Name: string; const Names: array of string): boolean;
var
  Candidate: string;
begin
  for Candidate in Names do
    if Candidate = Name then
      Exit(True);
  Result := False;
end;

// The name of the object, variable or material with this key, or the key
function KeyName(Pattern: TPattern; const Key: string): string;
var
  Node: TEvalNode;
  Material: TPatternMaterial;
begin
  Node := Pattern.FindNode(Key);
  if Assigned(Node) then
    Exit(Node.DisplayName);
  Material := Pattern.FindMaterial(Key);
  if Assigned(Material) then
    Exit(Material.Name);
  Result := Key;
end;

// A formula in the ID form, written with names and without spaces, a plain
// number written as the file writes numbers, so 8.0 and 8 are the same
function FormulaShape(Pattern: TPattern; const Stored: string): string;
var
  Index, Close: integer;
  Number: double;
begin
  Result := '';
  Index := 1;
  while Index <= Length(Stored) do
  begin
    if Stored[Index] = '{' then
    begin
      Close := Pos('}', Stored, Index);
      if Close > Index then
      begin
        Result := Result + KeyName(Pattern, Copy(Stored, Index + 1, Close - Index - 1));
        Index := Close + 1;
        Continue;
      end;
    end;
    if not (Stored[Index] in [' ', #9, #10, #13]) then
      Result := Result + Stored[Index];
    Inc(Index);
  end;
  if TextToFiniteFloat(Result, Number) then
    Result := FormatJSONFloat(Number);
end;

function MemberWithoutPlaces(const Path: string): string;
var
  Index: integer;
  InPlace: boolean;
begin
  Result := '';
  InPlace := False;
  for Index := 1 to Length(Path) do
    if Path[Index] = '[' then
    begin
      InPlace := True;
      Result := Result + '[';
    end
    else if Path[Index] = ']' then
    begin
      InPlace := False;
      Result := Result + ']';
    end
    else if not InPlace then
      Result := Result + Path[Index];
end;

// Every value in Data, as lines, with the kinds the table gives its members
procedure AddShapeLines(Pattern: TPattern; const Info: TOperationInfo; Data: TJSONData; const Path: string;
  var Lines: TShapeLines);
var
  Index: integer;
  Line: TShapeLine;
  Member: TOperationMember;
  Known: boolean;
begin
  case Data.JSONType of
    jtObject:
      for Index := 0 to Data.Count - 1 do
      begin
        if Path = '' then
          AddShapeLines(Pattern, Info, Data.Items[Index], TJSONObject(Data).Names[Index], Lines)
        else
          AddShapeLines(Pattern, Info, Data.Items[Index], Path + '.' + TJSONObject(Data).Names[Index], Lines);
      end;
    jtArray:
      for Index := 0 to Data.Count - 1 do
        AddShapeLines(Pattern, Info, Data.Items[Index], Path + '[' + IntToStr(Index + 1) + ']', Lines);
    else
    begin
      Line := Default(TShapeLine);
      Line.Path := Path;
      Line.Member := MemberWithoutPlaces(Path);
      Known := FindMember(Info, Line.Member, Member);
      if not Known and Line.Member.EndsWith('[]') then
        Known := FindMember(Info, Copy(Line.Member, 1, Length(Line.Member) - 2), Member);
      Line.Value := Data.AsString;
      Line.Structural := True;
      if Known then
        case Member.Kind of
          mkPoint, mkEdge, mkPiece, mkObject, mkMaterial:
            Line.Value := KeyName(Pattern, Data.AsString);
          mkLength, mkAngle, mkNumber, mkLengthOrRatio, mkFormula:
          begin
            Line.Value := FormulaShape(Pattern, Data.AsString);
            Line.Structural := False;
          end;
          mkSize, mkSizeOrNull, mkWhole, mkText:
            Line.Structural := False;
          // Choices and flags say how the object is made, so are compared as they are
          mkChoice, mkFlag, mkPatternObject, mkList, mkGroup, mkAnyObject: ;
        end;
      Insert(Line, Lines, Length(Lines));
    end;
  end;
end;

// The object's members as lines, its own ID, name and lock left out
function ObjectShape(Pattern: TPattern; DraftObject: TDraftObject; out TypeName: string): TShapeLines;
var
  Data: TJSONObject;
  Info: TOperationInfo;
begin
  Result := nil;
  Data := PatternObjectToJSON(DraftObject);
  try
    TypeName := Data.Get('type', '');
    FindOperationInfo(TypeName, Info);
    Data.Delete('id');
    Data.Delete('type');
    if Assigned(Data.Find('name')) then
      Data.Delete('name');
    if Assigned(Data.Find('locked')) then
      Data.Delete('locked');
    AddShapeLines(Pattern, Info, Data, '', Result);
  finally
    FreeAndNil(Data);
  end;
end;

function TypeTitle(const TypeName: string): string;
var
  Info: TOperationInfo;
begin
  if FindOperationInfo(TypeName, Info) then
    Result := Info.Title
  else
    Result := TypeName;
end;

function FindLine(const Lines: TShapeLines; const Path: string; out Line: TShapeLine): boolean;
var
  Candidate: TShapeLine;
begin
  for Candidate in Lines do
    if Candidate.Path = Path then
    begin
      Line := Candidate;
      Exit(True);
    end;
  Line := Default(TShapeLine);
  Result := False;
end;

// The first way Lines differ from Expected, as a message; '' when they match
function ShapeDifference(const Name: string; const Expected, Lines: TShapeLines; Match: TTourMatch): string;
var
  Want, Have: TShapeLine;
  Value: string;
begin
  for Want in Expected do
  begin
    if (Match = tmKind) and not Want.Structural then
      Continue;
    if FindLine(Lines, Want.Path, Have) then
      Value := Have.Value
    else
      Value := rsTourNothing;
    if not SameText(Value, Want.Value) then
      Exit(Format(rsTourDiffMember, [Name, Want.Member, Want.Value, Value]));
  end;
  for Have in Lines do
    if ((Match = tmAll) or Have.Structural) and not FindLine(Expected, Have.Path, Want) then
      Exit(Format(rsTourDiffMember, [Name, Have.Member, rsTourNothing, Have.Value]));
  Result := '';
end;

// How the user's object differs from the reference's; '' when it matches
function ObjectDifference(Reference, Pattern: TPattern; Expected, Actual: TDraftObject; Match: TTourMatch): string;
var
  ExpectedType, ActualType: string;
  ExpectedLines, ActualLines: TShapeLines;
begin
  ExpectedLines := ObjectShape(Reference, Expected, ExpectedType);
  ActualLines := ObjectShape(Pattern, Actual, ActualType);
  if ExpectedType <> ActualType then
    Exit(Format(rsTourDiffType, [Expected.DisplayName, TypeTitle(ExpectedType), TypeTitle(ActualType)]));
  Result := ShapeDifference(Expected.DisplayName, ExpectedLines, ActualLines, Match);
end;

function MaterialShape(Material: TPatternMaterial): TShapeLines;
var
  Data: TJSONObject;
  Index: integer;
  Line: TShapeLine;
begin
  Result := nil;
  Data := PatternMaterialToJSON(Material);
  try
    for Index := 0 to Data.Count - 1 do
      if (Data.Names[Index] <> 'id') and (Data.Names[Index] <> 'name') then
      begin
        Line.Path := Data.Names[Index];
        Line.Member := Line.Path;
        Line.Value := Data.Items[Index].AsString;
        Line.Structural := False;
        Insert(Line, Result, Length(Result));
      end;
  finally
    FreeAndNil(Data);
  end;
end;

{ TTourRunner }

constructor TTourRunner.Create(ATour: TTour; ACaller: TTourCaller);
begin
  inherited Create;
  FTour := ATour;
  FCaller := ACaller;
  FStepIndex := -1;
end;

destructor TTourRunner.Destroy;
begin
  FreeAndNil(FBefore);
  FreeAndNil(FAfter);
  inherited Destroy;
end;

function TTourRunner.NewReference: TPatternDocument;
begin
  Result := TPatternDocument.Create;
  Result.NewPattern(FTour.Units);
end;

function TTourRunner.RunStep(Document: TPatternDocument; Index: integer; out ErrorMessage: string): boolean;
var
  Call: TTourCall;
  Params: TJSONObject;
  Reason: string;
begin
  ErrorMessage := '';
  for Call in FTour.Steps[Index].Calls do
  begin
    if Assigned(Call.Params) then
      Params := Call.Params
    else
      Params := TJSONObject.Create;
    try
      if not FCaller.Call(Document, Call.Method, Params, Reason) then
      begin
        ErrorMessage := Format(rsTourCallFailed, [FTour.Steps[Index].Id, Reason]);
        Exit(False);
      end;
    finally
      if Params <> Call.Params then
        FreeAndNil(Params);
    end;
  end;
  Result := True;
end;

function TTourRunner.Replay(Document: TPatternDocument; Index: integer; out ErrorMessage: string): boolean;
var
  Earlier: integer;
begin
  ErrorMessage := '';
  Document.NewPattern(FTour.Units);
  for Earlier := 0 to Index - 1 do
    if not RunStep(Document, Earlier, ErrorMessage) then
      Exit(False);
  Result := True;
end;

function TTourRunner.GoToStep(Index: integer; out ErrorMessage: string): boolean;
begin
  if (Index < 0) or (Index > High(FTour.Steps)) then
  begin
    ErrorMessage := Format(rsTourNoStep, [Index + 1]);
    Exit(False);
  end;
  FreeAndNil(FBefore);
  FreeAndNil(FAfter);
  FStepIndex := -1;
  FBefore := NewReference;
  FAfter := NewReference;
  Result := Replay(FBefore, Index, ErrorMessage) and Replay(FAfter, Index, ErrorMessage) and RunStep(FAfter, Index, ErrorMessage);
  if Result then
    FStepIndex := Index;
end;

function TTourRunner.Next(out ErrorMessage: string): boolean;
begin
  ErrorMessage := '';
  if (FStepIndex < 0) or IsLastStep then
    Exit(GoToStep(FStepIndex + 1, ErrorMessage));
  // Each reference takes one step more
  Result := RunStep(FBefore, FStepIndex, ErrorMessage) and RunStep(FAfter, FStepIndex + 1, ErrorMessage);
  if Result then
    Inc(FStepIndex)
  else
    FStepIndex := -1;
end;

function TTourRunner.IsLastStep: boolean;
begin
  Result := FStepIndex = High(FTour.Steps);
end;

function TTourRunner.GetStep: TTourStep;
begin
  Result := FTour.Steps[FStepIndex];
end;

function TTourRunner.GetReference: TPattern;
begin
  Result := FAfter.Pattern;
end;

function TTourRunner.CheckObjects(Pattern: TPattern; const Wait: TTourWait; out Check: TTourCheck): boolean;
var
  Name: string;
  Expected, Actual: TDraftObject;
begin
  Check := Default(TTourCheck);
  Result := True;
  for Name in Wait.Names do
  begin
    Expected := Reference.FindObject(Name);
    Actual := Pattern.FindObject(Name);
    if not Assigned(Expected) or not Assigned(Actual) then
      Exit(False);
    Check.Message := ObjectDifference(Reference, Pattern, Expected, Actual, Wait.Match);
    if Check.Message <> '' then
    begin
      Check.Status := tsDiffers;
      Exit(False);
    end;
  end;
end;

function TTourRunner.CheckVariables(Pattern: TPattern; const Wait: TTourWait; out Check: TTourCheck): boolean;
var
  Name, Want, Have: string;
  Expected, Actual: TVariable;
begin
  Check := Default(TTourCheck);
  Result := True;
  for Name in Wait.Names do
  begin
    Expected := Reference.FindVariable(Name);
    Actual := Pattern.FindVariable(Name);
    if not Assigned(Expected) or not Assigned(Actual) then
      Exit(False);
    if Wait.Match = tmKind then
      Continue;
    Want := FormulaShape(Reference, Expected.Formula.StoredText);
    Have := FormulaShape(Pattern, Actual.Formula.StoredText);
    if Want <> Have then
    begin
      Check.Status := tsDiffers;
      Check.Message := Format(rsTourDiffMember, [Expected.DisplayName, 'formula', Want, Have]);
      Exit(False);
    end;
  end;
end;

function TTourRunner.CheckMaterials(Pattern: TPattern; const Wait: TTourWait; out Check: TTourCheck): boolean;
var
  Name: string;
  Expected, Actual: TPatternMaterial;
begin
  Check := Default(TTourCheck);
  Result := True;
  for Name in Wait.Names do
  begin
    Expected := Reference.FindMaterialNamed(Name);
    Actual := Pattern.FindMaterialNamed(Name);
    if not Assigned(Expected) or not Assigned(Actual) then
      Exit(False);
    if Wait.Match = tmKind then
      Continue;
    Check.Message := ShapeDifference(Expected.Name, MaterialShape(Expected), MaterialShape(Actual), tmAll);
    if Check.Message <> '' then
    begin
      Check.Status := tsDiffers;
      Exit(False);
    end;
  end;
end;

function TTourRunner.Check(Document: TPatternDocument; const UI: TTourUIState): TTourCheck;
var
  Wait: TTourWait;
  Name, Key: string;
  Selected: TStringList;
  Done: boolean;
begin
  Result := Default(TTourCheck);
  if FStepIndex < 0 then
    Exit;
  Wait := Step.Wait;
  Done := False;
  case Wait.Kind of
    twNext: ;
    twTool: Done := UI.Tool = Wait.Name;
    twTab: Done := UI.Tab = Wait.Name;
    twSelect:
    begin
      Selected := TStringList.Create;
      try
        Selected.CaseSensitive := False;
        for Key in UI.Selection do
          Selected.Add(KeyName(Document.Pattern, Key));
        Done := Selected.Count = Length(Wait.Names);
        for Name in Wait.Names do
          Done := Done and (Selected.IndexOf(Name) >= 0);
      finally
        FreeAndNil(Selected);
      end;
    end;
    twObjects: Done := CheckObjects(Document.Pattern, Wait, Result);
    twVariables: Done := CheckVariables(Document.Pattern, Wait, Result);
    twMaterials: Done := CheckMaterials(Document.Pattern, Wait, Result);
  end;
  if Done then
    Result.Status := tsDone;
end;

function TTourRunner.MatchesBefore(Document: TPatternDocument; out ErrorMessage: string): boolean;
var
  Index: integer;
  Expected: TDraftObject;
  Actual: TDraftObject;
  Pattern: TPattern;
begin
  ErrorMessage := '';
  Pattern := Document.Pattern;
  for Index := 0 to FBefore.Pattern.VariableCount - 1 do
    if not Assigned(Pattern.FindVariable(FBefore.Pattern.Variables[Index].Name)) then
    begin
      ErrorMessage := Format(rsTourMissing, [FBefore.Pattern.Variables[Index].DisplayName]);
      Exit(False);
    end;
  for Index := 0 to FBefore.Pattern.MaterialCount - 1 do
    if not Assigned(Pattern.FindMaterialNamed(FBefore.Pattern.Materials[Index].Name)) then
    begin
      ErrorMessage := Format(rsTourMissing, [FBefore.Pattern.Materials[Index].Name]);
      Exit(False);
    end;
  for Index := 0 to FBefore.Pattern.ObjectCount - 1 do
  begin
    Expected := FBefore.Pattern.Objects[Index];
    Actual := Pattern.FindObject(Expected.DisplayName);
    if not Assigned(Actual) then
    begin
      ErrorMessage := Format(rsTourMissing, [Expected.DisplayName]);
      Exit(False);
    end;
    if ObjectDifference(FBefore.Pattern, Pattern, Expected, Actual, tmKind) <> '' then
    begin
      ErrorMessage := Format(rsTourDiffersBefore, [Expected.DisplayName]);
      Exit(False);
    end;
  end;
  Result := True;
end;

function TTourRunner.ShowMe(Document: TPatternDocument; out ErrorMessage: string): boolean;
begin
  ErrorMessage := '';
  if FStepIndex < 0 then
    Exit(False);
  Result := RunStep(Document, FStepIndex, ErrorMessage);
end;

function IsCommandName(const Name: string): boolean;
var
  Command: TSelectionCommand;
  Kind: TTransformKind;
  View: TPieceViewCommand;
begin
  for Command := Low(TSelectionCommand) to High(TSelectionCommand) do
    if SELECTION_COMMAND_NAMES[Command] = Name then
      Exit(True);
  for Kind := Low(TTransformKind) to High(TTransformKind) do
    if TRANSFORM_KIND_NAMES[Kind] = Name then
      Exit(True);
  for View := Low(TPieceViewCommand) to High(TPieceViewCommand) do
    if PIECE_VIEW_NAMES[View] = Name then
      Exit(True);
  Result := InNames(Name, OTHER_COMMANDS);
end;

function CheckTourNames(ATour: TTour; Caller: TTourCaller; out ErrorMessage: string): boolean;
var
  Runner: TTourRunner;
  Index: integer;
  Step: TTourStep;
  Name: string;
  Made: boolean;
begin
  ErrorMessage := '';
  for Step in ATour.Steps do
  begin
    case Step.Point.Kind of
      ttTool:
        if not InNames(Step.Point.Name, CANVAS_TOOL_NAMES) then
          ErrorMessage := Format(rsTourUnknownTool, [Step.Id, Step.Point.Name]);
      ttTab:
        if not InNames(Step.Point.Name, TOUR_TAB_NAMES) then
          ErrorMessage := Format(rsTourUnknownTab, [Step.Id, Step.Point.Name]);
      ttCommand:
        if not IsCommandName(Step.Point.Name) then
          ErrorMessage := Format(rsTourUnknownCommand, [Step.Id, Step.Point.Name]);
      // A row depends on the object, and an object on the pattern
      ttNone, ttDrawAs, ttProperty, ttObject: ;
    end;
    case Step.Wait.Kind of
      twTool:
        if not InNames(Step.Wait.Name, CANVAS_TOOL_NAMES) then
          ErrorMessage := Format(rsTourUnknownTool, [Step.Id, Step.Wait.Name]);
      twTab:
        if not InNames(Step.Wait.Name, TOUR_TAB_NAMES) then
          ErrorMessage := Format(rsTourUnknownTab, [Step.Id, Step.Wait.Name]);
      twNext:
        if Length(Step.Calls) > 0 then
          ErrorMessage := Format(rsTourWaitsForNext, [Step.Id]);
      // Checked below, against what the tour's calls make
      twSelect, twObjects, twVariables, twMaterials: ;
    end;
    if ErrorMessage <> '' then
      Exit(False);
  end;
  // What each step waits for is made by then
  Runner := TTourRunner.Create(ATour, Caller);
  try
    for Index := 0 to High(ATour.Steps) do
    begin
      if Index = 0 then
        Result := Runner.GoToStep(0, ErrorMessage)
      else
        Result := Runner.Next(ErrorMessage);
      if not Result then
        Exit;
      Step := ATour.Steps[Index];
      for Name in Step.Wait.Names do
      begin
        case Step.Wait.Kind of
          twVariables: Made := Assigned(Runner.Reference.FindVariable(Name));
          twMaterials: Made := Assigned(Runner.Reference.FindMaterialNamed(Name));
          else
            Made := Assigned(Runner.Reference.FindObject(Name));
        end;
        if not Made then
        begin
          ErrorMessage := Format(rsTourNotMade, [Step.Id, Name]);
          Exit(False);
        end;
      end;
    end;
  finally
    FreeAndNil(Runner);
  end;
  Result := True;
end;

end.
