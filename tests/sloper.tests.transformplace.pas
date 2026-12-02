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

// Placing Rotate, Mirror and Move Copy with a ghost of the copies (#49).
unit Sloper.Tests.TransformPlace;

{$mode ObjFPC}{$H+}

interface

uses
  fpcunit, testregistry, Sloper.Tests.TestCase, Sloper.Core.Draft, Sloper.Core.Geometry, Sloper.Core.Pattern,
  Sloper.Core.Transform, Sloper.Document.PatternDocument, Sloper.Editor.SelectionEdits, Sloper.Editor.TransformPlace;

type
  TTestTransformPlace = class(TOSTestCase)
  private
    FDocument: TPatternDocument;
    FA, FB, FC, FD, FE, FLine, FAxis: string;
    function Pattern: TPattern;
    function Start(Kind: TTransformKind): TTransformPlace;
    function Aim(const Place: TTransformPlace; X, Y: double; NoSnap: boolean = False; Coarse: boolean = False): TTransformAim;
    function Click(var Place: TTransformPlace; X, Y: double; out Edit: TSelectionEdit): TTransformClickResult;
    // Where the copy of the point with Key is
    function CopyOf(const Key: string): TVec2;
    procedure AssertGhostHas(const Ghost: TTransformAim; const Point: TVec2);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestRotateNeedsPivot;
    procedure TestRotateFollowsPointer;
    procedure TestRotateSnapsOntoPoint;
    procedure TestRotateSnapsAlongEdge;
    procedure TestRotateSteps;
    procedure TestRotateMakesOneStep;
    procedure TestAimChangesNothing;
    procedure TestMoveOntoPointKeepsFormulas;
    procedure TestMoveInOpenSpace;
    procedure TestMoveAside;
    procedure TestMirrorInEdge;
    procedure TestMirrorInTwoPoints;
    procedure TestMirrorMissed;
  end;

implementation

uses
  SysUtils, Math, Sloper.Core.Bounds;

const
  RADIUS = 3;

procedure TTestTransformPlace.SetUp;
begin
  FDocument := TPatternDocument.Create;
  FA := Pattern.AddFreePoint('A', '0', '0').Key;
  FB := Pattern.AddFreePoint('B', '100', '0').Key;
  // Straight up from A
  FC := Pattern.AddFreePoint('C', '0', '-100').Key;
  FD := Pattern.AddFreePoint('D', '-50', '50').Key;
  FE := Pattern.AddFreePoint('E', '-50', '150').Key;
  FLine := Pattern.AddLine(FA, FB, erOutline).Key;
  // Straight down, x = -50
  FAxis := Pattern.AddLine(FD, FE, erConstruction).Key;
  Pattern.Evaluate;
end;

procedure TTestTransformPlace.TearDown;
begin
  FreeAndNil(FDocument);
end;

function TTestTransformPlace.Pattern: TPattern;
begin
  Result := FDocument.Pattern;
end;

function TTestTransformPlace.Start(Kind: TTransformKind): TTransformPlace;
begin
  Result := StartTransformPlace(Kind, [FLine]);
end;

function TTestTransformPlace.Aim(const Place: TTransformPlace; X, Y: double; NoSnap, Coarse: boolean): TTransformAim;
begin
  Result := TransformAim(Pattern, Place, Vec2(X, Y), RADIUS, NoSnap, Coarse);
end;

function TTestTransformPlace.Click(var Place: TTransformPlace; X, Y: double; out Edit: TSelectionEdit): TTransformClickResult;
var
  Message: string;
begin
  Result := TransformClick(FDocument, Place, Vec2(X, Y), RADIUS, False, False, Edit, Message);
  AssertFalse('no change left open', FDocument.ChangeOpen);
end;

function TTestTransformPlace.CopyOf(const Key: string): TVec2;
var
  Index: integer;
begin
  for Index := 0 to Pattern.ObjectCount - 1 do
    if (Pattern.Objects[Index] is TPointCopy) and (TPointCopy(Pattern.Objects[Index]).Source = Key) then
      Exit(TPointObject(Pattern.Objects[Index]).Position);
  Fail('no copy of ' + Key);
end;

procedure TTestTransformPlace.AssertGhostHas(const Ghost: TTransformAim; const Point: TVec2);
var
  Each: TVec2;
begin
  for Each in Ghost.Points do
    if Distance(Each, Point) < 0.01 then
      Exit;
  Fail(Format('no ghost point at %g, %g', [Point.X, Point.Y]));
end;

procedure TTestTransformPlace.TestRotateNeedsPivot;
var
  Place: TTransformPlace;
  Edit: TSelectionEdit;
begin
  Place := Start(tkRotate);
  AssertFalse('nothing to place yet', Aim(Place, 50, 50).Ready);
  AssertEquals(rsPlacePickPivot, Aim(Place, 50, 50).Message);
  AssertTrue('open space', Click(Place, 50, 50, Edit) = tcMissed);
  AssertTrue('a point', Click(Place, 1, 1, Edit) = tcPicked);
  AssertEquals(FA, Place.PointKey);
end;

// The sources' centre, (50, 0), turns to face the pointer
procedure TTestTransformPlace.TestRotateFollowsPointer;
var
  Place: TTransformPlace;
  Ghost: TTransformAim;
begin
  Place := Start(tkRotate);
  Place.PointKey := FA;
  Ghost := Aim(Place, 100 * Cos(DegToRad(37.4)), -100 * Sin(DegToRad(37.4)));
  AssertTrue(Ghost.Ready);
  AssertEquals('37', Ghost.Spec.Angle);
  AssertEquals(FA, Ghost.Spec.Pivot);
  AssertGhostHas(Ghost, Vec2(100 * Cos(DegToRad(37)), -100 * Sin(DegToRad(37))));
  AssertEquals('one edge', 1, Length(Ghost.Lines));
  AssertEquals(Format(rsPlaceTurn, ['37']), Ghost.Message);
end;

// Dart closing: B turns onto the line from A to C
procedure TTestTransformPlace.TestRotateSnapsOntoPoint;
var
  Place: TTransformPlace;
  Ghost: TTransformAim;
begin
  Place := Start(tkRotate);
  Place.PointKey := FA;
  Ghost := Aim(Place, 100 * Cos(DegToRad(88.6)), -100 * Sin(DegToRad(88.6)));
  AssertEquals('90', Ghost.Spec.Angle);
  AssertTrue('marked', Ghost.HasMark);
  AssertPointsNear('at C', Vec2(0, -100), Ghost.Mark);
  AssertEquals(Format(rsPlaceTurnOnto, ['90', 'B', 'C']), Ghost.Message);
  AssertGhostHas(Ghost, Vec2(0, -100));
  Ghost := Aim(Place, 100 * Cos(DegToRad(88.6)), -100 * Sin(DegToRad(88.6)), True);
  AssertEquals('free of snapping', '88.6', Ghost.Spec.Angle);
end;

// The line turns to lie along the axis line, which runs straight down
procedure TTestTransformPlace.TestRotateSnapsAlongEdge;
var
  Place: TTransformPlace;
  Ghost: TTransformAim;
begin
  Pattern.Evaluate;
  Place := Start(tkRotate);
  Place.PointKey := FA;
  // Down is -90
  Ghost := Aim(Place, 100 * Cos(DegToRad(-88.8)), -100 * Sin(DegToRad(-88.8)));
  AssertEquals('-90', Ghost.Spec.Angle);
  AssertEquals(Format(rsPlaceTurnAlong, ['-90', 'Line_A_B', 'Line_D_E']), Ghost.Message);
end;

procedure TTestTransformPlace.TestRotateSteps;
var
  Place: TTransformPlace;
begin
  Place := Start(tkRotate);
  Place.PointKey := FA;
  AssertEquals('15 degree steps', '30', Aim(Place, 100 * Cos(DegToRad(37.4)), -100 * Sin(DegToRad(37.4)), False, True).Spec.Angle);
  AssertEquals('-15', Aim(Place, 100 * Cos(DegToRad(-14)), -100 * Sin(DegToRad(-14)), False, True).Spec.Angle);
end;

procedure TTestTransformPlace.TestRotateMakesOneStep;
var
  Place: TTransformPlace;
  Edit: TSelectionEdit;
  Transform: TTransformObject;
begin
  Place := Start(tkRotate);
  AssertTrue(Click(Place, 0, 0, Edit) = tcPicked);
  AssertTrue(Click(Place, 1, -100, Edit) = tcMade);
  AssertTrue(Edit.Message, Edit.Done);
  Transform := TTransformObject(Pattern.FindNode(Edit.Selection[0]));
  AssertEquals('90', Pattern.FormulaText(Transform, 'angle'));
  AssertPointsNear('B onto the line to C', Vec2(0, -100), CopyOf(FB));
  AssertEquals('its step', rsTransformRotateCopy, FDocument.UndoDescription);
  AssertTrue(FDocument.Undo);
  AssertFalse('one step', FDocument.CanUndo);
end;

procedure TTestTransformPlace.TestAimChangesNothing;
var
  Place: TTransformPlace;
begin
  Place := Start(tkMove);
  Place.HasBase := True;
  Aim(Place, 20, 20);
  Place := Start(tkMirror);
  Aim(Place, -50, 100);
  AssertFalse(FDocument.CanUndo);
  AssertFalse(FDocument.ChangeOpen);
end;

procedure TTestTransformPlace.TestMoveOntoPointKeepsFormulas;
var
  Place: TTransformPlace;
  Edit: TSelectionEdit;
  Transform: TTransformObject;
begin
  Place := Start(tkMove);
  AssertEquals(rsPlacePickBase, Aim(Place, 0, 0).Message);
  AssertTrue(Click(Place, 1, 1, Edit) = tcPicked);
  AssertEquals(FA, Place.BaseKey);
  AssertEquals(Format(rsPlaceMoveOnto, ['A', 'C']), Aim(Place, 1, -99).Message);
  AssertTrue(Click(Place, 1, -99, Edit) = tcMade);
  AssertTrue(Edit.Message, Edit.Done);
  Transform := TTransformObject(Pattern.FindNode(Edit.Selection[0]));
  AssertEquals('C.x - A.x', Pattern.FormulaText(Transform, 'dx'));
  AssertEquals('C.y - A.y', Pattern.FormulaText(Transform, 'dy'));
  AssertPointsNear('copied', Vec2(100, -100), CopyOf(FB));
  // It follows C
  AssertTrue(Pattern.SetFormula(Pattern.FindNode(FC), 'x', '10'));
  Pattern.Evaluate;
  AssertPointsNear('copied', Vec2(110, -100), CopyOf(FB));
end;

procedure TTestTransformPlace.TestMoveInOpenSpace;
var
  Place: TTransformPlace;
  Ghost: TTransformAim;
begin
  Place := Start(tkMove);
  Place.HasBase := True;
  Place.Base := Vec2(10, 10);
  Ghost := Aim(Place, 40.04, 30, True);
  AssertEquals('30', Ghost.Spec.DX);
  AssertEquals('20', Ghost.Spec.DY);
  AssertGhostHas(Ghost, Vec2(130, 20));
end;

// A second click on the base puts the copies beside the sources
procedure TTestTransformPlace.TestMoveAside;
var
  Place: TTransformPlace;
  Edit: TSelectionEdit;
  Transform: TTransformObject;
begin
  Place := Start(tkMove);
  AssertTrue(Click(Place, 0, 0, Edit) = tcPicked);
  AssertEquals(rsPlaceMoveAside, Aim(Place, 1, 0).Message);
  AssertTrue(Click(Place, 1, 0, Edit) = tcMade);
  Transform := TTransformObject(Pattern.FindNode(Edit.Selection[0]));
  AssertEquals(MoveAsideText(Pattern, [FLine]), Pattern.FormulaText(Transform, 'dx'));
  AssertEquals('0', Pattern.FormulaText(Transform, 'dy'));
end;

procedure TTestTransformPlace.TestMirrorInEdge;
var
  Place: TTransformPlace;
  Ghost: TTransformAim;
  Edit: TSelectionEdit;
begin
  Place := Start(tkMirror);
  Ghost := Aim(Place, -50, 100);
  AssertTrue(Ghost.Ready);
  AssertEquals(FAxis, Ghost.Spec.AxisEdge);
  AssertGhostHas(Ghost, Vec2(-200, 0));
  AssertTrue(Click(Place, -50, 100, Edit) = tcMade);
  AssertTrue(Edit.Message, Edit.Done);
  AssertPointsNear('copied', Vec2(-200, 0), CopyOf(FB));
end;

procedure TTestTransformPlace.TestMirrorInTwoPoints;
var
  Place: TTransformPlace;
  Ghost: TTransformAim;
  Edit: TSelectionEdit;
begin
  Place := Start(tkMirror);
  AssertTrue(Click(Place, 0, -100, Edit) = tcPicked);
  AssertEquals(FC, Place.PointKey);
  Ghost := Aim(Place, 30, 30);
  AssertFalse('open space', Ghost.Ready);
  AssertEquals(rsPlacePickSecond, Ghost.Message);
  // Mirrored in the line from C through (30, 30) as the pointer moves
  AssertTrue('a ghost meanwhile', Length(Ghost.Points) > 0);
  Ghost := Aim(Place, 0, 1);
  AssertTrue('A', Ghost.Ready);
  AssertEquals(FA, Ghost.Spec.AxisB);
  AssertGhostHas(Ghost, Vec2(-100, 0));
  AssertTrue(Click(Place, 0, 1, Edit) = tcMade);
  AssertPointsNear('copied', Vec2(-100, 0), CopyOf(FB));
end;

procedure TTestTransformPlace.TestMirrorMissed;
var
  Place: TTransformPlace;
  Edit: TSelectionEdit;
begin
  Place := Start(tkMirror);
  AssertTrue(Click(Place, 300, 300, Edit) = tcMissed);
  AssertTrue(Click(Place, 0, -100, Edit) = tcPicked);
  AssertTrue('the same point again', Click(Place, 0, -100, Edit) = tcMissed);
  AssertFalse(FDocument.CanUndo);
end;

initialization
  RegisterTest(TTestTransformPlace);
end.
