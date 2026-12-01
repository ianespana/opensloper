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

// The grips just inside the ends of a selected line or curve, and dragging
// one to another point. Nothing changes until it is dropped. Both editors'
// canvases use these. No LCL dependency.
unit Sloper.Editor.EndGrips;

{$mode ObjFPC}{$H+}

interface

uses
  SysUtils, Sloper.Core.Draft, Sloper.Core.Geometry, Sloper.Core.Pattern, Sloper.Document.PatternDocument, Sloper.Editor.SelectionEdits,
  Sloper.Editor.Snap;

const
  // How far in from an end its grip is, in pixels; an edge shorter on screen
  // than MIN_GRIP_GAPS of these shows none
  GRIP_GAP = 16;
  MIN_GRIP_GAPS = 4;

type
  TEndGrip = record
    EdgeKey: string;
    AtStart: boolean;
    Position: TVec2;
  end;

  TEndGripArray = array of TEndGrip;

// Whether the edge's start or end can be moved to another point
function HasGrip(Pattern: TPattern; Edge: TEdgeObject; AtStart: boolean): boolean;
// The grips of the one edge selected, Gap mm in from its ends; none for
// anything else, or when it is too short
function EndGrips(Pattern: TPattern; const Selection: TStringArray; Gap: double): TEndGripArray;
// The nearest grip within Radius mm of At, unless At is nearer the end itself
function GripAt(Pattern: TPattern; const Selection: TStringArray; const At: TVec2; Radius, Gap: double; out Grip: TEndGrip): boolean;
// Where the end dragged to At snaps, as the Line tool's from the edge's other
// end. The edge itself, and its parts, are not snapped to.
function ReconnectSnap(Pattern: TPattern; const EdgeKey: string; AtStart: boolean; const At: TVec2; Radius: double): TSnap;
// What dropping it there would do, or why it would not; '' on its own point
function ReconnectDescription(Pattern: TPattern; const EdgeKey: string; AtStart: boolean; const Snap: TSnap): string;
// The edge as it would be, as a polyline
function ReconnectPreview(Pattern: TPattern; const EdgeKey: string; AtStart: boolean; const Position: TVec2): TVec2Array;
// Drops it, making the point the snap describes, as one undo step. Says when
// it opened a gap in a piece. Not Done and no message on its own point.
function ReconnectStep(Document: TPatternDocument; const EdgeKey: string; AtStart: boolean; const Snap: TSnap): TSelectionEdit;
// The same to a point that exists
function ReconnectPointStep(Document: TPatternDocument; const EdgeKey: string; AtStart: boolean; const PointKey: string): TSelectionEdit;

resourcestring
  rsReconnectEnd = 'Reconnect end';
  rsReconnectStartAt = 'Start %s at %s';
  rsReconnectEndAt = 'End %s at %s';
  rsReconnectStartNew = 'Start %s: %s';
  rsReconnectEndNew = 'End %s: %s';
  rsReconnectGap = '%s: %s';

implementation

uses
  Sloper.Core.EvalTypes, Sloper.Core.Bezier, Sloper.Core.Evaluator, Sloper.Core.Piece, Sloper.Core.Reconnect;

const
  // How closely the preview follows a curve, in mm
  PREVIEW_FLATNESS = 0.1;

// The edge whose end it is, or nil
function TargetOf(Pattern: TPattern; const EdgeKey: string; AtStart: boolean): TEdgeObject;
var
  Node: TEvalNode;
  TargetAtStart: boolean;
  Reason: string;
begin
  Node := Pattern.FindNode(EdgeKey);
  Result := nil;
  if Node is TEdgeObject then
    Result := ReconnectTarget(Pattern, TEdgeObject(Node), AtStart, TargetAtStart, Reason);
end;

// The target's point at that end
function EndOf(Target: TEdgeObject; AtStart: boolean): string;
begin
  if AtStart then
    Result := Target.StartKey
  else
    Result := Target.EndKey;
end;

function HasGrip(Pattern: TPattern; Edge: TEdgeObject; AtStart: boolean): boolean;
var
  Target: TEdgeObject;
begin
  Target := TargetOf(Pattern, Edge.Key, AtStart);
  Result := Assigned(Target) and not Pattern.IsLocked(Target) and not Pattern.IsLocked(Edge);
end;

function EndGrips(Pattern: TPattern; const Selection: TStringArray; Gap: double): TEndGripArray;
var
  Node: TEvalNode;
  Edge: TEdgeObject;

  procedure Add(AtStart: boolean; Along: double);
  var
    Grip: TEndGrip;
  begin
    if not HasGrip(Pattern, Edge, AtStart) then
      Exit;
    Grip.EdgeKey := Edge.Key;
    Grip.AtStart := AtStart;
    Grip.Position := Edge.PointAtLength(Along);
    Insert(Grip, Result, Length(Result));
  end;

begin
  Result := nil;
  if Length(Selection) <> 1 then
    Exit;
  Node := Pattern.FindNode(Selection[0]);
  if not (Node is TEdgeObject) then
    Exit;
  Edge := TEdgeObject(Node);
  if not Edge.HasResult or not Pattern.IsActive(Edge) or (Edge.Length < MIN_GRIP_GAPS * Gap) then
    Exit;
  Add(True, Gap);
  Add(False, Edge.Length - Gap);
end;

function GripAt(Pattern: TPattern; const Selection: TStringArray; const At: TVec2; Radius, Gap: double; out Grip: TEndGrip): boolean;
var
  Candidate: TEndGrip;
  Edge: TEdgeObject;
  Best, Away: double;
  EndAt: TVec2;
begin
  Result := False;
  Grip := Default(TEndGrip);
  Best := Radius;
  for Candidate in EndGrips(Pattern, Selection, Gap) do
  begin
    Edge := TEdgeObject(Pattern.FindNode(Candidate.EdgeKey));
    if Candidate.AtStart then
      EndAt := Edge.PointAtLength(0)
    else
      EndAt := Edge.PointAtLength(Edge.Length);
    Away := Distance(Candidate.Position, At);
    if (Away > Best) or (Distance(EndAt, At) < Away) then
      Continue;
    Best := Away;
    Grip := Candidate;
    Result := True;
  end;
end;

// The other end, where the Line tool's line would start
function OtherEndSnap(Pattern: TPattern; Target: TEdgeObject; AtStart: boolean): TSnap;
begin
  Result := Default(TSnap);
  Result.Kind := snPoint;
  Result.PointKey := EndOf(Target, not AtStart);
  Result.Position := TPointObject(Pattern.FindNode(Result.PointKey)).Position;
end;

function ReconnectSnap(Pattern: TPattern; const EdgeKey: string; AtStart: boolean; const At: TVec2; Radius: double): TSnap;
var
  Target: TEdgeObject;
  Other: TSnap;

// The edge, a part of it, or an edge that reads it, where its end cannot be
  function OnItself(const Key: string): boolean;
  begin
    Result := (Key <> '') and ((Key = Target.Key) or Pattern.Reaches(Pattern.FindNode(Key), Target));
  end;

begin
  Result := Default(TSnap);
  Result.Position := At;
  Target := TargetOf(Pattern, EdgeKey, AtStart);
  if not Assigned(Target) then
    Exit;
  Other := OtherEndSnap(Pattern, Target, AtStart);
  Result := FindSnap(Pattern, At, Radius, Other.PointKey);
  if (Result.Kind in [snEdge, snCrossing]) and (OnItself(Result.EdgeKey) or OnItself(Result.OtherEdgeKey)) then
  begin
    Result := Default(TSnap);
    Result.Position := At;
  end;
  // Lined up with a point that reads the edge is no more use
  if (Result.Kind in [snHorizontal, snVertical]) and Pattern.Reaches(Pattern.FindNode(Result.PointKey), Target) then
    Result.Kind := snFree;
  Result := LineEndSnap(Result, Other);
end;

function IsOwnEnd(Target: TEdgeObject; AtStart: boolean; const Snap: TSnap): boolean;
begin
  Result := (Snap.Kind = snPoint) and (Snap.PointKey = EndOf(Target, AtStart));
end;

function SnapPointKey(const Snap: TSnap): string;
begin
  Result := '';
  if Snap.Kind = snPoint then
    Result := Snap.PointKey;
end;

function ReconnectDescription(Pattern: TPattern; const EdgeKey: string; AtStart: boolean; const Snap: TSnap): string;
var
  Target, Edge: TEdgeObject;
  Template: string;
begin
  Result := '';
  Target := TargetOf(Pattern, EdgeKey, AtStart);
  if not Assigned(Target) or IsOwnEnd(Target, AtStart, Snap) then
    Exit;
  Edge := TEdgeObject(Pattern.FindNode(EdgeKey));
  Result := ReconnectRefusal(Pattern, Edge, AtStart, SnapPointKey(Snap));
  if Result <> '' then
    Exit;
  if Snap.Kind = snPoint then
  begin
    Template := rsReconnectEndAt;
    if AtStart then
      Template := rsReconnectStartAt;
    Exit(Format(Template, [Target.DisplayName, Pattern.FindNode(Snap.PointKey).DisplayName]));
  end;
  Template := rsReconnectEndNew;
  if AtStart then
    Template := rsReconnectStartNew;
  Result := Format(Template, [Target.DisplayName, SnapDescription(Pattern, Snap)]);
end;

function ReconnectPreview(Pattern: TPattern; const EdgeKey: string; AtStart: boolean; const Position: TVec2): TVec2Array;
var
  Target: TEdgeObject;
  Segments: TEdgeSegmentArray;
  Last: integer;
  Segment: TEdgeSegment;
  Sample: TCurveSample;

  procedure Add(const At: TVec2);
  begin
    Insert(At, Result, Length(Result));
  end;

begin
  Result := nil;
  Target := TargetOf(Pattern, EdgeKey, AtStart);
  if not Assigned(Target) or (Length(Target.Segments) = 0) then
    Exit;
  Segments := Copy(Target.Segments);
  Last := High(Segments);
  // A curve's handle goes with its end
  if AtStart then
  begin
    Segments[0].Curve.P1 := Segments[0].Curve.P1 + (Position - Segments[0].Curve.P0);
    Segments[0].Curve.P0 := Position;
    Segments[0].Line.P1 := Position;
  end
  else
  begin
    Segments[Last].Curve.P2 := Segments[Last].Curve.P2 + (Position - Segments[Last].Curve.P3);
    Segments[Last].Curve.P3 := Position;
    Segments[Last].Line.P2 := Position;
  end;
  for Segment in Segments do
    if Segment.Kind = skLine then
    begin
      Add(Segment.Line.P1);
      Add(Segment.Line.P2);
    end
    else
      for Sample in Segment.Curve.Flatten(PREVIEW_FLATNESS) do
        Add(Sample.Point);
end;

// The pieces that fail, for telling which the change made fail
function FailingPieces(Pattern: TPattern): TStringArray;
var
  Index: integer;
begin
  Result := nil;
  for Index := 0 to Pattern.ObjectCount - 1 do
    if (Pattern.Objects[Index] is TPieceObject) and (Pattern.Objects[Index].State <> esValid) then
      Insert(Pattern.Objects[Index].Key, Result, Length(Result));
end;

function NewlyFailing(Pattern: TPattern; const Before: TStringArray): string;
var
  Key, Earlier: string;
  Known: boolean;
begin
  for Key in FailingPieces(Pattern) do
  begin
    Known := False;
    for Earlier in Before do
      Known := Known or (Earlier = Key);
    if not Known then
      Exit(Format(rsReconnectGap, [Pattern.FindNode(Key).DisplayName, Pattern.FindNode(Key).Message]));
  end;
  Result := '';
end;

function ReconnectStep(Document: TPatternDocument; const EdgeKey: string; AtStart: boolean; const Snap: TSnap): TSelectionEdit;
var
  Pattern: TPattern;
  Target: TEdgeObject;
  PointKey: string;
  Failing: TStringArray;
  Done: boolean;
begin
  Result := Default(TSelectionEdit);
  Pattern := Document.Pattern;
  Target := TargetOf(Pattern, EdgeKey, AtStart);
  if not Assigned(Target) or IsOwnEnd(Target, AtStart, Snap) then
    Exit;
  // Before a point is made for it
  Result.Message := ReconnectRefusal(Pattern, TEdgeObject(Pattern.FindNode(EdgeKey)), AtStart, SnapPointKey(Snap));
  if Result.Message <> '' then
    Exit;
  Failing := FailingPieces(Pattern);
  Document.BeginChange(rsReconnectEnd);
  PointKey := PointFromSnap(Pattern, Snap);
  Done := (PointKey <> '') and Pattern.ReconnectEdge(TEdgeObject(Pattern.FindNode(EdgeKey)), AtStart, PointKey);
  Result.Message := Pattern.LastError;
  Result.Done := Document.Commit(Done);
  if Document.ChangeRefused then
    Result.Message := Pattern.LastError;
  if not Result.Done then
    Exit;
  Result.Reselect := True;
  Result.Selection := [EdgeKey];
  Result.Message := NewlyFailing(Pattern, Failing);
end;

function ReconnectPointStep(Document: TPatternDocument; const EdgeKey: string; AtStart: boolean; const PointKey: string): TSelectionEdit;
var
  Snap: TSnap;
begin
  Snap := Default(TSnap);
  Snap.Kind := snPoint;
  Snap.PointKey := PointKey;
  Result := ReconnectStep(Document, EdgeKey, AtStart, Snap);
end;

end.
