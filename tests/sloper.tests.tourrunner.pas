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

// The tour runner: its references, each kind of wait, what it says when the
// user's object differs, Show me and the names a tour may use
unit Sloper.Tests.TourRunner;

{$mode ObjFPC}{$H+}

interface

uses
  fpcunit, testregistry, Sloper.Tests.TestCase, Sloper.Core.Tour, Sloper.Document.PatternDocument, Sloper.Editor.Tour,
  Sloper.API.TourCaller;

type
  TTestTourRunner = class(TOSTestCase)
  private
    FTour: TTour;
    FCaller: TApiTourCaller;
    FRunner: TTourRunner;
    FDocument: TPatternDocument;
    procedure AtStep(const Id: string);
    procedure Call(const Method, Params: string);
    function CheckNow: TTourCheck;
    function CheckWith(const UI: TTourUIState): TTourCheck;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestStepsMakeTheReference;
    procedure TestNextCarriesTheReferenceOn;
    procedure TestToolAndTab;
    procedure TestSelection;
    procedure TestVariableNumbersMatchByValue;
    procedure TestKindMatchesTypeAndInputs;
    procedure TestAllMatchesFormulas;
    procedure TestEdgeByItsName;
    procedure TestMaterials;
    procedure TestShowMeIsLabelled;
    procedure TestReplayAndMatchesBefore;
    procedure TestCallerRefusesFilesAndReading;
    procedure TestTourNames;
  end;

implementation

uses
  SysUtils, fpjson, Sloper.Core.JSON, Sloper.Core.Pattern, Sloper.Core.PatternFile;

const
  TOUR =
    '{"format": "tour", "version": 1, "units": "cm", "title": "Test", "steps": [' +
    '{"id": "vars", "say": "Variables", "point": {"tab": "variables"}, "wait": {"variables": ["width"]},' +
    ' "do": [{"method": "add_variable", "params": {"name": "width", "formula": "40"}}]},' +
    '{"id": "tool", "say": "Line tool", "point": {"tool": "line"}, "wait": {"tool": "line"}},' +
    '{"id": "a", "say": "A", "wait": {"objects": ["A"], "match": "kind"},' +
    ' "do": [{"method": "add_point", "params": {"type": "freePoint", "x": "0", "y": "0"}}]},' +
    '{"id": "b", "say": "B", "wait": {"objects": ["B"], "match": "kind"},' +
    ' "do": [{"method": "add_point", "params": {"type": "offsetPoint", "base": "A", "mode": "polar", "length": "30", "angle": "0"}}]},' +
    '{"id": "line", "say": "Line", "wait": {"objects": ["Line_A_B"], "match": "kind"},' +
    ' "do": [{"method": "add_edge", "params": {"type": "line", "start": "A", "end": "B"}}]},' +
    '{"id": "len", "say": "Length", "point": {"property": "length"}, "wait": {"objects": ["B"]},' +
    ' "do": [{"method": "set_formula", "params": {"name": "B", "field": "length", "formula": "#width / 2"}}]},' +
    '{"id": "lining", "say": "Lining", "point": {"tab": "materials"}, "wait": {"materials": ["Lining"]},' +
    ' "do": [{"method": "add_material", "params": {"name": "Lining", "color": "#C9A66B", "fill": "hatch"}}]},' +
    '{"id": "select", "say": "Select", "wait": {"select": ["Line_A_B"]}},' +
    '{"id": "done", "say": "Done"}]}';

procedure TTestTourRunner.SetUp;
var
  Err: string;
begin
  FTour := TTour.Create;
  if not FTour.LoadFromText(TOUR, Err) then
    raise Exception.Create(Err);
  FCaller := TApiTourCaller.Create;
  FRunner := TTourRunner.Create(FTour, FCaller);
  FDocument := TPatternDocument.Create;
end;

procedure TTestTourRunner.TearDown;
begin
  FreeAndNil(FRunner);
  FreeAndNil(FCaller);
  FreeAndNil(FTour);
  FreeAndNil(FDocument);
end;

// At step Id, with the user's pattern as the tour leaves it before the step
procedure TTestTourRunner.AtStep(const Id: string);
var
  Err: string;
begin
  AssertTrue(Err, FRunner.GoToStep(FTour.IndexOfStep(Id), Err));
  AssertTrue(Err, FRunner.Replay(FDocument, FRunner.StepIndex, Err));
end;

// The user doing something, through the API
procedure TTestTourRunner.Call(const Method, Params: string);
var
  Obj: TJSONObject;
  Err: string;
begin
  AssertTrue(Err, ParseJSONObject(Params, Obj, Err));
  try
    if not FCaller.Call(FDocument, Method, Obj, Err) then
      Fail(Method + ': ' + Err);
  finally
    FreeAndNil(Obj);
  end;
end;

function TTestTourRunner.CheckWith(const UI: TTourUIState): TTourCheck;
begin
  Result := FRunner.Check(FDocument, UI);
end;

function TTestTourRunner.CheckNow: TTourCheck;
begin
  Result := CheckWith(Default(TTourUIState));
end;

procedure TTestTourRunner.TestStepsMakeTheReference;
var
  Err: string;
begin
  AssertTrue(Err, FRunner.GoToStep(FTour.IndexOfStep('a'), Err));
  AssertNotNull('A after its step', FRunner.Reference.FindObject('A'));
  AssertNull('B not yet', FRunner.Reference.FindObject('B'));
  AssertTrue(Err, FRunner.GoToStep(FTour.IndexOfStep('done'), Err));
  AssertTrue(FRunner.IsLastStep);
  AssertNotNull(FRunner.Reference.FindObject('Line_A_B'));
  AssertEquals('#width / 2', FRunner.Reference.FormulaText(FRunner.Reference.FindObject('B'), 'length'));
  AssertFalse(FRunner.Next(Err));
  AssertFalse(FRunner.GoToStep(-1, Err));
end;

// The pattern as its file, without the identity each new pattern makes afresh
function Definitions(Pattern: TPattern): string;
var
  Lines: TStringArray;
  Line: string;
begin
  Result := '';
  Lines := SavePatternToText(Pattern, False).Split([#10]);
  for Line in Lines do
    if Pos('"identity"', Line) = 0 then
      Result := Result + Line + #10;
end;

procedure TTestTourRunner.TestNextCarriesTheReferenceOn;
var
  Err: string;
  Index: integer;
  Stepped: TStringArray;
begin
  Stepped := nil;
  AssertTrue(Err, FRunner.GoToStep(0, Err));
  repeat
    Insert(Definitions(FRunner.Reference), Stepped, Length(Stepped));
  until FRunner.IsLastStep or not FRunner.Next(Err);
  AssertEquals(Err, Length(FTour.Steps), Length(Stepped));
  // The same as going to each step afresh
  for Index := 0 to High(FTour.Steps) do
  begin
    AssertTrue(Err, FRunner.GoToStep(Index, Err));
    AssertEquals(FTour.Steps[Index].Id, Stepped[Index], Definitions(FRunner.Reference));
  end;
end;

procedure TTestTourRunner.TestToolAndTab;
var
  UI: TTourUIState;
begin
  AtStep('tool');
  UI := Default(TTourUIState);
  UI.Tool := 'select';
  AssertTrue(CheckWith(UI).Status = tsWaiting);
  UI.Tool := 'line';
  AssertTrue(CheckWith(UI).Status = tsDone);
  AtStep('done');
  AssertTrue('no wait: until Next', CheckWith(UI).Status = tsWaiting);
end;

procedure TTestTourRunner.TestSelection;
var
  UI: TTourUIState;
begin
  AtStep('select');
  UI := Default(TTourUIState);
  AssertTrue(CheckWith(UI).Status = tsWaiting);
  UI.Selection := [FDocument.Pattern.FindObject('Line_A_B').Key];
  AssertTrue(CheckWith(UI).Status = tsDone);
  UI.Selection := [FDocument.Pattern.FindObject('Line_A_B').Key, FDocument.Pattern.FindObject('A').Key];
  AssertTrue('and no others', CheckWith(UI).Status = tsWaiting);
end;

procedure TTestTourRunner.TestVariableNumbersMatchByValue;
var
  Outcome: TTourCheck;
begin
  AtStep('vars');
  AssertTrue(CheckNow.Status = tsWaiting);
  Call('add_variable', '{"name": "width", "formula": "41"}');
  Outcome := CheckNow;
  AssertTrue(Outcome.Status = tsDiffers);
  AssertEquals('#width''s formula should be 40, not 41', Outcome.Message);
  Call('set_formula', '{"name": "width", "field": "formula", "formula": "40.0"}');
  AssertTrue(CheckNow.Message, CheckNow.Status = tsDone);
end;

procedure TTestTourRunner.TestKindMatchesTypeAndInputs;
var
  Outcome: TTourCheck;
begin
  AtStep('b');
  Call('add_point', '{"type": "freePoint", "x": "30", "y": "0"}');
  Outcome := CheckNow;
  AssertTrue(Outcome.Status = tsDiffers);
  AssertEquals('B should be: Offset point (it is: Free point)', Outcome.Message);
  FDocument.Undo;
  AssertTrue(CheckNow.Status = tsWaiting);
  // A click puts it about there: the length is not compared
  Call('add_point', '{"type": "offsetPoint", "base": "A", "mode": "polar", "length": "27.5", "angle": "0"}');
  AssertTrue(CheckNow.Message, CheckNow.Status = tsDone);
  FDocument.Undo;
  Call('add_point', '{"type": "offsetPoint", "base": "A", "mode": "cartesian", "dx": "30", "dy": "0"}');
  Outcome := CheckNow;
  AssertTrue(Outcome.Status = tsDiffers);
  AssertEquals('B''s mode should be polar, not cartesian', Outcome.Message);
end;

procedure TTestTourRunner.TestAllMatchesFormulas;
var
  Outcome: TTourCheck;
begin
  AtStep('len');
  Outcome := CheckNow;
  AssertTrue(Outcome.Status = tsDiffers);
  AssertEquals('B''s length should be #width/2, not 30', Outcome.Message);
  Call('set_formula', '{"name": "B", "field": "length", "formula": "#width/2"}');
  AssertTrue('spaces do not count: ' + CheckNow.Message, CheckNow.Status = tsDone);
end;

procedure TTestTourRunner.TestEdgeByItsName;
var
  Outcome: TTourCheck;
begin
  AtStep('line');
  Call('add_edge', '{"type": "line", "start": "B", "end": "A"}');
  Outcome := CheckNow;
  AssertTrue('Line_B_A is another name', Outcome.Status = tsWaiting);
  FDocument.Undo;
  Call('add_edge', '{"type": "line", "start": "A", "end": "B"}');
  AssertTrue(CheckNow.Message, CheckNow.Status = tsDone);
end;

procedure TTestTourRunner.TestMaterials;
var
  Outcome: TTourCheck;
begin
  AtStep('lining');
  Call('add_material', '{"name": "Lining", "color": "#c9a66b", "fill": "tint"}');
  Outcome := CheckNow;
  AssertTrue(Outcome.Status = tsDiffers);
  AssertEquals('Lining''s fill should be hatch, not tint', Outcome.Message);
  Call('set_material', '{"material": "Lining", "fill": "hatch"}');
  AssertTrue('colours in any case: ' + CheckNow.Message, CheckNow.Status = tsDone);
end;

procedure TTestTourRunner.TestShowMeIsLabelled;
var
  Err: string;
  UI: TTourUIState;
begin
  AtStep('b');
  AssertTrue(Err, FRunner.ShowMe(FDocument, Err));
  AssertTrue(CheckNow.Status = tsDone);
  AssertTrue(FDocument.UndoDescription, FDocument.UndoDescription.StartsWith(rsTourChangePrefix));
  // A step with only a wait does nothing
  AtStep('tool');
  AssertTrue(Err, FRunner.ShowMe(FDocument, Err));
  UI := Default(TTourUIState);
  AssertTrue(CheckWith(UI).Status = tsWaiting);
end;

procedure TTestTourRunner.TestReplayAndMatchesBefore;
var
  Err: string;
begin
  AtStep('line');
  AssertTrue(Err, FRunner.MatchesBefore(FDocument, Err));
  Call('delete', '{"name": "B", "inUse": "delete"}');
  AssertFalse(FRunner.MatchesBefore(FDocument, Err));
  AssertTrue(Err, Pos('B is not in the pattern', Err) = 1);
  AssertFalse('Show me would fail', FRunner.ShowMe(FDocument, Err));
  AssertTrue(Err, Pos('Step "line"', Err) = 1);
  // Starting the step again puts it right
  AssertTrue(Err, FRunner.Replay(FDocument, FRunner.StepIndex, Err));
  AssertTrue(Err, FRunner.MatchesBefore(FDocument, Err));
  AssertFalse('a new pattern: nothing to undo', FDocument.CanUndo and not FDocument.UndoDescription.StartsWith(rsTourChangePrefix));
end;

procedure TTestTourRunner.TestCallerRefusesFilesAndReading;
const
  REFUSED: array[0..5] of string = ('open', 'save', 'export', 'import_variables', 'list_objects', 'no_such_method');
var
  Name, Err: string;
  Params: TJSONObject;
begin
  Params := TJSONObject.Create(['path', '/tmp/x.sloper']);
  try
    for Name in REFUSED do
    begin
      AssertFalse(Name, FCaller.Call(FDocument, Name, Params, Err));
      AssertEquals(Format(rsTourMethodRefused, [Name]), Err);
    end;
  finally
    FreeAndNil(Params);
  end;
  // A refused edit says why
  Params := TJSONObject.Create(['name', 'Nothing']);
  try
    AssertFalse(FCaller.Call(FDocument, 'delete', Params, Err));
    AssertTrue(Err <> '');
  finally
    FreeAndNil(Params);
  end;
end;

procedure TTestTourRunner.TestTourNames;
const
  BAD: array[0..5, 0..1] of string = (
    ('"point": {"tool": "pencil"}', 'tool there is not: pencil'),
    ('"wait": {"tool": "pencil"}', 'tool there is not: pencil'),
    ('"point": {"tab": "claude"}', 'tab there is not: claude'),
    ('"point": {"command": "explode"}', 'command there is not: explode'),
    ('"wait": {"objects": ["Z"]}, "do": [{"method": "add_point", "params": {"type": "freePoint", "x": "0", "y": "0"}}]',
    'waits for Z'),
    ('"do": [{"method": "add_point", "params": {"type": "freePoint", "x": "0", "y": "0"}}]', 'Next would skip'));
var
  Err: string;
  Index: integer;
  Other: TTour;
begin
  AssertTrue(Err, CheckTourNames(FTour, FCaller, Err));
  Other := TTour.Create;
  try
    for Index := Low(BAD) to High(BAD) do
    begin
      AssertTrue(Err, Other.LoadFromText('{"format": "tour", "version": 1, "units": "mm", "title": "T", "steps": [' +
        '{"id": "s", "say": "S", ' + BAD[Index, 0] + '}]}', Err));
      AssertFalse(BAD[Index, 0], CheckTourNames(Other, FCaller, Err));
      AssertTrue(Err, Pos(BAD[Index, 1], Err) > 0);
    end;
    AssertTrue(Err, Other.LoadFromText('{"format": "tour", "version": 1, "units": "mm", "title": "T", "steps": [' +
      '{"id": "s", "say": "S", "wait": {"objects": ["A"]}, "do": [{"method": "save", "params": {"path": "x.sloper"}}]}]}', Err));
    AssertFalse(CheckTourNames(Other, FCaller, Err));
    AssertTrue(Err, Pos('may not call save', Err) > 0);
  finally
    FreeAndNil(Other);
  end;
end;

initialization
  RegisterTest(TTestTourRunner);
end.
