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

// Moving one end of a line, curve or curve path to another point. The edge
// keeps everything else, and what follows its end (parts, offsets, copies)
// follows the new one. TPattern's ReconnectEdge calls these. No LCL dependency.
unit Sloper.Core.Reconnect;

{$mode ObjFPC}{$H+}

interface

uses
  Sloper.Core.Draft, Sloper.Core.Pattern;

// The edge whose end it is and which end: a split edge's part stands for the
// whole edge at its outer end. Nil, with the Reason, for an edge with no ends
// to move and for the end at a split.
function ReconnectTarget(Pattern: TPattern; Edge: TEdgeObject; AtStart: boolean; out TargetAtStart: boolean;
  out Reason: string): TEdgeObject;
// Why the end cannot go to the point, or ''. PointId is '' for a new point
// that reads neither the edge nor anything that does.
function ReconnectRefusal(Pattern: TPattern; Edge: TEdgeObject; AtStart: boolean; const PointId: string): string;
// The old point stays. False with the reason in the pattern's LastError.
function ReconnectEdge(Pattern: TPattern; Edge: TEdgeObject; AtStart: boolean; const PointId: string): boolean;

resourcestring
  rsReconnectNoEnds = '%s has no end that can go to another point';
  rsReconnectAtSplit = 'This end of %s is where its edge is split';
  rsReconnectSameEnds = '%s cannot start and end at %s';
  rsReconnectNode = '%s already runs through %s';
  rsReconnectCorner = '%s rounds the corner at this end of %s';
  rsReconnectCopied = '%s copies %s but not the point its end would go to';

implementation

uses
  SysUtils, Sloper.Core.Evaluator, Sloper.Core.Transform;

type
  // An edge whose end moves, and the point it goes to
  TEndMove = record
    Edge: TEdgeObject;
    AtStart: boolean;
    Key: string;
  end;

  TEndMoves = array of TEndMove;

function EndKeyOf(Edge: TEdgeObject; AtStart: boolean): string;
begin
  if AtStart then
    Result := Edge.StartKey
  else
    Result := Edge.EndKey;
end;

function ReconnectTarget(Pattern: TPattern; Edge: TEdgeObject; AtStart: boolean; out TargetAtStart: boolean;
  out Reason: string): TEdgeObject;
begin
  Reason := '';
  TargetAtStart := AtStart;
  Result := Edge;
  while Result is TSplitPart do
  begin
    if (TSplitPart(Result).Part = 1) <> AtStart then
    begin
      Reason := Format(rsReconnectAtSplit, [Edge.DisplayName]);
      Exit(nil);
    end;
    Result := Pattern.FindNode(TSplitPart(Result).Source) as TEdgeObject;
  end;
  if (Result.ClassType = TLineObject) or (Result.ClassType = TCurveObject) or (Result.ClassType = TCurvePathObject) then
    Exit;
  Reason := Format(rsReconnectNoEnds, [Edge.DisplayName]);
  Result := nil;
end;

// The copy of the point that the same transform makes, or ''
function CopyOfPoint(Pattern: TPattern; const TransformKey, PointKey: string): string;
var
  Index: integer;
begin
  for Index := 0 to Pattern.ObjectCount - 1 do
    if (Pattern.Objects[Index] is TPointCopy) and (TPointCopy(Pattern.Objects[Index]).TransformKey = TransformKey) and
      (TPointCopy(Pattern.Objects[Index]).Source = PointKey) then
      Exit(Pattern.Objects[Index].Key);
  Result := '';
end;

// Adds the edge's end and the ends of all that follow it. Reason, when one
// cannot follow, is why.
procedure AddMoves(Pattern: TPattern; Edge: TEdgeObject; AtStart: boolean; const Key: string; var Moves: TEndMoves; var Reason: string);
var
  Move: TEndMove;
  Index: integer;
  Follower: TDraftObject;
  CopyKey: string;
  Run: TRunEdgeArray;
begin
  Move.Edge := Edge;
  Move.AtStart := AtStart;
  Move.Key := Key;
  Insert(Move, Moves, Length(Moves));
  for Index := 0 to Pattern.ObjectCount - 1 do
  begin
    Follower := Pattern.Objects[Index];
    if (Follower is TSplitPart) and (TSplitPart(Follower).Source = Edge.Key) then
    begin
      if (TSplitPart(Follower).Part = 1) = AtStart then
        AddMoves(Pattern, TSplitPart(Follower), AtStart, Key, Moves, Reason);
    end
    else if Follower is TOffsetEdge then
    begin
      Run := TOffsetEdge(Follower).Run;
      if (Run[0].EdgeKey = Edge.Key) and (Run[0].Reversed <> AtStart) then
        AddMoves(Pattern, TOffsetEdge(Follower), True, Key, Moves, Reason);
      if (Run[High(Run)].EdgeKey = Edge.Key) and (Run[High(Run)].Reversed = AtStart) then
        AddMoves(Pattern, TOffsetEdge(Follower), False, Key, Moves, Reason);
    end
    else if (Follower is TEdgeCopy) and (TEdgeCopy(Follower).Source = Edge.Key) then
    begin
      CopyKey := '';
      if Key <> '' then
        CopyKey := CopyOfPoint(Pattern, TEdgeCopy(Follower).TransformKey, Key);
      if CopyKey = '' then
      begin
        if Reason = '' then
          Reason := Format(rsReconnectCopied, [Pattern.FindNode(TEdgeCopy(Follower).TransformKey).DisplayName, Edge.DisplayName]);
      end
      else if Pattern.IsLocked(Follower) then
        Reason := Format(rsPatternLocked, [Follower.DisplayName])
      else
        AddMoves(Pattern, TEdgeCopy(Follower), AtStart, CopyKey, Moves, Reason);
    end
    else if (Follower is TCornerArc) and (TCornerArc(Follower).Vertex = EndKeyOf(Edge, AtStart)) and
      ((TCornerArc(Follower).EdgeA = Edge.Key) or (TCornerArc(Follower).EdgeB = Edge.Key)) then
      Reason := Format(rsReconnectCorner, [Follower.DisplayName, Edge.DisplayName]);
  end;
end;

function PlanMoves(Pattern: TPattern; Edge: TEdgeObject; AtStart: boolean; const PointId: string; out Reason: string): TEndMoves;
var
  Target: TEdgeObject;
  TargetAtStart: boolean;
  Key: string;
  Point: TEvalNode;
begin
  Result := nil;
  Target := ReconnectTarget(Pattern, Edge, AtStart, TargetAtStart, Reason);
  if not Assigned(Target) then
    Exit;
  if Pattern.IsLocked(Target) or Pattern.IsLocked(Edge) then
  begin
    Reason := Format(rsPatternLocked, [Target.DisplayName]);
    Exit;
  end;
  if PointId <> '' then
  begin
    if not Pattern.CheckPoint(PointId) then
    begin
      Reason := Pattern.LastError;
      Exit;
    end;
    Point := Pattern.FindNode(PointId);
    if PointId = EndKeyOf(Target, TargetAtStart) then
      Exit;
    if PointId = EndKeyOf(Target, not TargetAtStart) then
      Reason := Format(rsReconnectSameEnds, [Target.DisplayName, Point.DisplayName])
    else if Pattern.Reaches(Point, Target) then
      Reason := Format(rsPatternCycle, [Target.DisplayName, Point.DisplayName, Point.DisplayName, Target.DisplayName])
    else if Target is TCurvePathObject then
      for Key in TCurvePathObject(Target).NodeKeys do
        if Key = PointId then
          Reason := Format(rsReconnectNode, [Target.DisplayName, Point.DisplayName]);
    if Reason <> '' then
      Exit;
  end;
  AddMoves(Pattern, Target, TargetAtStart, PointId, Result, Reason);
end;

function ReconnectRefusal(Pattern: TPattern; Edge: TEdgeObject; AtStart: boolean; const PointId: string): string;
begin
  PlanMoves(Pattern, Edge, AtStart, PointId, Result);
end;

function ReconnectEdge(Pattern: TPattern; Edge: TEdgeObject; AtStart: boolean; const PointId: string): boolean;
var
  Moves: TEndMoves;
  Move: TEndMove;
  Reason: string;
begin
  // A repeat's point that nothing used yet gets its ID
  Moves := PlanMoves(Pattern, Edge, AtStart, Pattern.UsePoint(PointId), Reason);
  if Reason <> '' then
    Exit(Pattern.SetError(Reason));
  Pattern.ForgetGraph;
  for Move in Moves do
    Move.Edge.SetEndKey(Move.AtStart, Move.Key);
  Pattern.UpdateDerivedNames;
  Pattern.OrderObjectsByInputs;
  Result := True;
end;

end.
