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

// The grips of a selected edge's ends, and dropping one on a point, an edge or
// open space.
unit Sloper.Tests.EndGrips;

{$mode ObjFPC}{$H+}

interface

uses
  fpcunit, testregistry, Sloper.Tests.TestCase, Sloper.Core.Draft, Sloper.Core.Geometry, Sloper.Core.Pattern,
  Sloper.Document.PatternDocument, Sloper.Editor.EndGrips, Sloper.Editor.SelectionEdits, Sloper.Editor.Snap;

type
  TTestEndGrips = class(TOSTestCase)
  private
    FDocument: TPatternDocument;
    FA, FB, FC, FLine: string;
    function Pattern: TPattern;
    function Line: TEdgeObject;
    function Drop(AtStart: boolean; X, Y: double): TSelectionEdit;
    procedure AssertOneStep(const Edit: TSelectionEdit);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestGripsInsideEnds;
    procedure TestNoGripsWhenShort;
    procedure TestNoGripsForOthers;
    procedure TestPartHasOuterGrip;
    procedure TestGripAt;
    procedure TestDropOnPoint;
    procedure TestDropInOpenSpace;
    procedure TestDropOnEdge;
    procedure TestDropOnItselfIsOpenSpace;
    procedure TestDropOnOwnEnd;
    procedure TestDropOnOtherEndRefused;
    procedure TestLevelWithOtherEnd;
    procedure TestRefusedMakesNoPoint;
    procedure TestSaysGap;
    procedure TestPreviewLine;
    procedure TestPreviewCurveIsWhatDropMakes;
    procedure TestPropertyStep;
  end;

implementation

uses
  SysUtils, Sloper.Core.EvalTypes, Sloper.Core.Piece, Sloper.Core.PieceDetect, Sloper.Core.Reconnect, Sloper.Core.Transform,
  Sloper.Editor.PropertyRows;

procedure TTestEndGrips.SetUp;
begin
  FDocument := TPatternDocument.Create;
  FA := Pattern.AddFreePoint('A', '0', '0').Key;
  FB := Pattern.AddFreePoint('B', '100', '0').Key;
  FC := Pattern.AddFreePoint('C', '30', '60').Key;
  FLine := Pattern.AddLine(FA, FB, erOutline).Key;
  Pattern.Evaluate;
end;

procedure TTestEndGrips.TearDown;
begin
  FreeAndNil(FDocument);
end;

function TTestEndGrips.Pattern: TPattern;
begin
  Result := FDocument.Pattern;
end;

function TTestEndGrips.Line: TEdgeObject;
begin
  Result := TEdgeObject(Pattern.FindNode(FLine));
end;

function TTestEndGrips.Drop(AtStart: boolean; X, Y: double): TSelectionEdit;
begin
  Result := ReconnectStep(FDocument, FLine, AtStart, ReconnectSnap(Pattern, FLine, AtStart, Vec2(X, Y), 5));
  AssertFalse('no change left open', FDocument.ChangeOpen);
end;

procedure TTestEndGrips.AssertOneStep(const Edit: TSelectionEdit);
begin
  AssertTrue(Edit.Message, Edit.Done);
  AssertEquals(rsReconnectEnd, FDocument.UndoDescription);
  AssertTrue(FDocument.Undo);
  AssertFalse('one step', FDocument.CanUndo);
  AssertEquals(FB, Line.EndKey);
  AssertTrue(FDocument.Redo);
end;

procedure TTestEndGrips.TestGripsInsideEnds;
var
  Grips: TEndGripArray;
begin
  Grips := EndGrips(Pattern, [FLine], 10);
  AssertEquals(2, Length(Grips));
  AssertTrue(Grips[0].AtStart);
  AssertPointsNear('start', Vec2(10, 0), Grips[0].Position);
  AssertFalse(Grips[1].AtStart);
  AssertPointsNear('end', Vec2(90, 0), Grips[1].Position);
end;

procedure TTestEndGrips.TestNoGripsWhenShort;
begin
  AssertEquals(2, Length(EndGrips(Pattern, [FLine], 25)));
  AssertEquals(0, Length(EndGrips(Pattern, [FLine], 25.1)));
end;

procedure TTestEndGrips.TestNoGripsForOthers;
begin
  AssertEquals('nothing', 0, Length(EndGrips(Pattern, nil, 10)));
  AssertEquals('a point', 0, Length(EndGrips(Pattern, [FA], 10)));
  AssertEquals('two', 0, Length(EndGrips(Pattern, [FLine, FA], 10)));
  AssertEquals('gone', 0, Length(EndGrips(Pattern, ['999'], 10)));
  AssertEquals('circle', 0, Length(EndGrips(Pattern, [Pattern.AddCircle(FA, '50').Key], 1)));
  AssertTrue(Pattern.SetLocked(Line, True));
  AssertEquals('locked', 0, Length(EndGrips(Pattern, [FLine], 10)));
end;

procedure TTestEndGrips.TestPartHasOuterGrip;
var
  First, Second: TSplitPart;
  Grips: TEndGripArray;
begin
  AssertTrue(Pattern.SplitEdge(FLine, Pattern.AddAlongEdgePoint('M', FLine, False, amRatio, '0.5').Key, First, Second));
  Pattern.Evaluate;
  Grips := EndGrips(Pattern, [Second.Key], 5);
  AssertEquals(1, Length(Grips));
  AssertFalse(Grips[0].AtStart);
end;

procedure TTestEndGrips.TestGripAt;
var
  Grip: TEndGrip;
begin
  AssertTrue(GripAt(Pattern, [FLine], Vec2(88, 1), 7, 10, Grip));
  AssertFalse(Grip.AtStart);
  AssertFalse('nearer the end itself', GripAt(Pattern, [FLine], Vec2(96, 0), 7, 10, Grip));
  AssertFalse('too far', GripAt(Pattern, [FLine], Vec2(50, 0), 7, 10, Grip));
end;

procedure TTestEndGrips.TestDropOnPoint;
var
  Snap: TSnap;
  Edit: TSelectionEdit;
begin
  Snap := ReconnectSnap(Pattern, FLine, False, Vec2(31, 60), 5);
  AssertEquals(Format(rsReconnectEndAt, ['Line_A_B', 'C']), ReconnectDescription(Pattern, FLine, False, Snap));
  AssertEquals(Format(rsReconnectStartAt, ['Line_A_B', 'C']), ReconnectDescription(Pattern, FLine, True, Snap));
  Edit := Drop(False, 31, 60);
  AssertEquals(FC, Line.EndKey);
  AssertEquals(FLine, Edit.Selection[0]);
  AssertEquals('', Edit.Message);
  AssertOneStep(Edit);
end;

// As the Line tool's end: across and down from the other end
procedure TTestEndGrips.TestDropInOpenSpace;
var
  Edit: TSelectionEdit;
  Made: TPointObject;
begin
  Edit := Drop(False, 70, 35);
  Made := TPointObject(Pattern.FindNode(Line.EndKey));
  AssertTrue(Made is TOffsetPoint);
  AssertEquals(FA, TOffsetPoint(Made).Base);
  AssertPointsNear('there', Vec2(70, 35), Made.Position);
  AssertNotNull('the old point stays', Pattern.FindNode(FB));
  AssertOneStep(Edit);
end;

procedure TTestEndGrips.TestDropOnEdge;
var
  Other: string;
begin
  Other := Pattern.AddLine(FC, Pattern.AddFreePoint('D', '130', '60').Key).Key;
  Pattern.Evaluate;
  AssertTrue(Drop(False, 80, 61).Done);
  AssertTrue(Pattern.FindNode(Line.EndKey) is TAlongEdgePoint);
  AssertEquals(Other, TAlongEdgePoint(Pattern.FindNode(Line.EndKey)).Edge);
end;

procedure TTestEndGrips.TestDropOnItselfIsOpenSpace;
begin
  AssertTrue(Drop(False, 60, 2).Done);
  AssertTrue(Pattern.FindNode(Line.EndKey) is TPointObject);
  AssertFalse(Pattern.FindNode(Line.EndKey) is TAlongEdgePoint);
  AssertTrue(Line.Message, Line.State = esValid);
end;

procedure TTestEndGrips.TestDropOnOwnEnd;
var
  Edit: TSelectionEdit;
begin
  Edit := Drop(False, 100, 1);
  AssertFalse(Edit.Done);
  AssertEquals('', Edit.Message);
  AssertFalse(FDocument.CanUndo);
end;

procedure TTestEndGrips.TestDropOnOtherEndRefused;
var
  Edit: TSelectionEdit;
begin
  Edit := Drop(False, 0, 1);
  AssertFalse(Edit.Done);
  AssertEquals(Format(rsReconnectSameEnds, ['Line_A_B', 'A']), Edit.Message);
  AssertFalse(FDocument.CanUndo);
end;

procedure TTestEndGrips.TestLevelWithOtherEnd;
var
  Snap: TSnap;
begin
  Snap := ReconnectSnap(Pattern, FLine, True, Vec2(101, 50), 5);
  AssertTrue(Snap.Kind = snVertical);
  AssertEquals(FB, Snap.PointKey);
end;

// A transform copies the line, and cannot copy a point that is not made yet
procedure TTestEndGrips.TestRefusedMakesNoPoint;
var
  Spec: TTransformSpec;
  Edit: TSelectionEdit;
  Count: integer;
begin
  Spec := Default(TTransformSpec);
  Spec.Kind := tkMove;
  Spec.Sources := [FLine];
  Spec.DX := '0';
  Spec.DY := '300';
  AssertNotNull(Pattern.AddTransform(Spec));
  Pattern.Evaluate;
  Count := Pattern.ObjectCount;
  Edit := Drop(False, 70, 35);
  AssertFalse(Edit.Done);
  AssertTrue(Edit.Message <> '');
  AssertEquals(Count, Pattern.ObjectCount);
end;

procedure TTestEndGrips.TestSaysGap;
var
  Path: TPiecePath;
  Err, D: string;
  Edit: TSelectionEdit;
begin
  Pattern.AddLine(FB, FC, erOutline);
  Pattern.AddLine(FC, FA, erOutline);
  D := Pattern.AddFreePoint('D', '80', '-40').Key;
  Pattern.Evaluate;
  AssertTrue(Err, DetectPiecePath(Pattern, Vec2(40, 10), Path, Err));
  AssertNotNull(Pattern.AddPiece('Front', Path, '10'));
  Pattern.Evaluate;
  Edit := Drop(False, 80, -40);
  AssertTrue(Edit.Message, Edit.Done);
  AssertEquals(D, Line.EndKey);
  AssertTrue(Edit.Message, Pos('Front: ', Edit.Message) = 1);
end;

procedure TTestEndGrips.TestPreviewLine;
var
  Preview: TVec2Array;
begin
  Preview := ReconnectPreview(Pattern, FLine, True, Vec2(5, 7));
  AssertEquals(2, Length(Preview));
  AssertPointsNear('start', Vec2(5, 7), Preview[0]);
  AssertPointsNear('end', Vec2(100, 0), Preview[1]);
  AssertPointsNear('the line itself stays', Vec2(0, 0), Line.PointAtLength(0));
end;

procedure TTestEndGrips.TestPreviewCurveIsWhatDropMakes;
var
  Preview, After: TVec2Array;
  Index: integer;
begin
  FLine := Pattern.AddCurve(FA, FB, '45', '40', '120', '30').Key;
  Pattern.Evaluate;
  Preview := ReconnectPreview(Pattern, FLine, False, Vec2(30, 60));
  AssertTrue(Drop(False, 30, 60).Done);
  After := Line.Flatten(0.1);
  AssertEquals(Length(After), Length(Preview));
  for Index := 0 to High(After) do
    AssertPointsNear('point ' + IntToStr(Index), After[Index], Preview[Index]);
end;

procedure TTestEndGrips.TestPropertyStep;
var
  Reason: string;
  Keys: TStringArray;
  Index: integer;
begin
  Keys := EdgeEndKeys(Pattern);
  AssertEquals(FB, Keys[EdgeEndIndex(Pattern, Line, False)]);
  Index := 0;
  while Keys[Index] <> FC do
    Inc(Index);
  AssertTrue(Reason, SetEdgeEndStep(FDocument, Line, False, Index, Reason));
  AssertEquals(FC, Line.EndKey);
  AssertEquals(FC, Keys[EdgeEndIndex(Pattern, Line, False)]);
  AssertTrue('the same again', SetEdgeEndStep(FDocument, Line, False, Index, Reason));
  AssertTrue(FDocument.Undo);
  AssertFalse('one step', FDocument.CanUndo);
  AssertFalse('no such point', SetEdgeEndStep(FDocument, Line, False, 99, Reason));
  AssertFalse('the other end', SetEdgeEndStep(FDocument, Line, False, EdgeEndIndex(Pattern, Line, True), Reason));
  AssertTrue(Reason <> '');
end;

initialization
  RegisterTest(TTestEndGrips);

end.
