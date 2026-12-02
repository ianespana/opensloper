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

// Inserting and removing the nodes of a curve path, and making them corners
// or smooth. A node inserted on the curve keeps its shape, and one removed
// that was just inserted gives it back. A plain curve becomes a curve path.
// The edge keeps its ID, name and users, and formulas go on reading the nodes
// they read, though their numbers change. TPattern's InsertNode,
// InsertNodeAt, RemoveNodes and SetCorner call these. No LCL dependency.
unit Sloper.Core.CurveNodes;

{$mode ObjFPC}{$H+}

interface

uses
  SysUtils, Sloper.Core.Draft, Sloper.Core.Pattern;

// Runs the curve or curve path through the point, between the nodes either
// side of the place on it nearest the point. Nil, with the reason in
// LastError, for any other edge, a locked one, a point that reads the curve or
// that it runs through, and a place at its end.
function InsertNode(Pattern: TPattern; Edge: TEdgeObject; const PointId: string): TCurvePathObject;
// The same through a new point on the curve, Position mm along it: an offset
// across and down from the node before
function InsertNodeAt(Pattern: TPattern; Edge: TEdgeObject; Position: double): TCurvePathObject;
// Takes the inner nodes at these points out; the points stay. Nil, with the
// reason, when one is not an inner node, or two nodes left side by side would
// be the same point.
function RemoveNodes(Pattern: TPattern; Edge: TEdgeObject; const PointIds: TStringArray): TCurvePathObject;
// Why RemoveNodes would refuse, or ''
function RemoveNodesRefusal(Pattern: TPattern; Edge: TEdgeObject; const PointIds: TStringArray): string;
// Makes the inner nodes at these points corners, each with an angle in that
// starts as its angle, so nothing moves; or smooth again, dropping it, so the
// segment arriving turns to the angle. Nil, with the reason, for a node that
// is not inner or is already so.
function SetCorner(Pattern: TPattern; Edge: TEdgeObject; const PointIds: TStringArray; Corner: boolean): TCurvePathObject;
// Why SetCorner would refuse, or ''
function SetCornerRefusal(Pattern: TPattern; Edge: TEdgeObject; const PointIds: TStringArray; Corner: boolean): string;

resourcestring
  rsNodeNotACurve = '%s is not a curve, so it has no nodes to change';
  rsNodeNoShape = '%s has no shape to keep';
  rsNodeNoPlace = '%s has no place yet';
  rsNodeReads = '%s is placed from %s, so %s cannot run through it';
  rsNodeAlready = '%s already runs through %s';
  rsNodeAtEnd = '%s is nearest an end of %s; Shift+click with the Curve tool carries a curve on';
  rsNodeTooNear = 'This is too near a node of %s';
  rsNodeNotInner = '%s is not an inner node of %s';
  rsNodeLeavesPair = 'Without it, %s would run from %s to itself';
  rsNodeNotAPath = '%s is not a curve path, so it has no inner nodes';
  rsNodeAlreadyCorner = '%s is already a corner of %s';
  rsNodeAlreadySmooth = '%s is already smooth on %s';

implementation

uses
  Math, StrUtils, Sloper.Core.Bezier, Sloper.Core.EvalTypes, Sloper.Core.Evaluator, Sloper.Core.Formula, Sloper.Core.FormulaLexer,
  Sloper.Core.Geometry, Sloper.Core.Transform,
  Sloper.Core.Units;

const
  // Decimals written, so that a curve stays within a thousandth of a mm: of an
  // angle in degrees, of a factor, and of a length in each unit
  ANGLE_DECIMALS = 5;
  FACTOR_DECIMALS = 7;
  LENGTH_DECIMALS: array[TMeasureUnit] of integer = (4, 5, 6);
  // A formula multiplied back to within this of itself is itself again
  FACTOR_TOLERANCE = 1E-4;
  // A new node is at least this far along the curve from the next (mm)
  MIN_NODE_GAP = 0.5;
  // Where a node is taken to lie between its neighbours when its handles do
  // not say
  MIN_NODE_SHARE = 0.05;
  FACTOR_SEPARATOR = ') * ';
  // Cannot be in a formula
  RENUMBERED = #1;

type
  TNode = record
    Key: string;
    // Its number before, from 1; 0 for a new one
    Number: integer;
    // Direction of travel, and the handles' lengths, in stored form; the
    // angle in only at a corner
    Angle, AngleIn, LengthIn, LengthOut: string;
    // Their lengths now, in mm
    InNow, OutNow: double;
    At: TVec2;
  end;

  TNodes = array of TNode;

function NumberText(Value: double; Decimals: integer): string;
var
  Formats: TFormatSettings;
begin
  Formats := DefaultFormatSettings;
  Formats.DecimalSeparator := '.';
  Result := FormatFloat('0.' + StringOfChar('#', Decimals), Value, Formats);
  if Result = '-0' then
    Result := '0';
end;

function LengthText(Pattern: TPattern; Millimetres: double): string;
begin
  Result := NumberText(Millimetres / MILLIMETRES_PER_UNIT[Pattern.Units], LENGTH_DECIMALS[Pattern.Units]);
end;

// Whether a number written by itself, not read from other objects
function IsNumber(const Text: string): boolean;
var
  Formats: TFormatSettings;
  Value: double;
begin
  Formats := DefaultFormatSettings;
  Formats.DecimalSeparator := '.';
  Result := TryStrToFloat(Text, Value, Formats);
end;

// Text is "(Inner) * Factor", as Scaled writes it
function SplitFactor(const Text: string; out Inner: string; out Factor: double): boolean;
var
  Cut, Index, Depth: integer;
  Formats: TFormatSettings;
begin
  Result := False;
  Cut := RPos(FACTOR_SEPARATOR, Text);
  if (Cut = 0) or not StartsStr('(', Text) then
    Exit;
  Formats := DefaultFormatSettings;
  Formats.DecimalSeparator := '.';
  if not TryStrToFloat(System.Copy(Text, Cut + Length(FACTOR_SEPARATOR), MaxInt), Factor, Formats) then
    Exit;
  // The first bracket is the one that closes there
  Depth := 0;
  for Index := 1 to Cut do
  begin
    if Text[Index] = '(' then
      Inc(Depth)
    else if Text[Index] = ')' then
      Dec(Depth);
    if (Depth = 0) and (Index < Cut) then
      Exit;
  end;
  Inner := System.Copy(Text, 2, Cut - 2);
  Result := True;
end;

// A handle's length times Factor, Now being its length in mm: a number stays
// a number, and a formula is kept and multiplied
function Scaled(Pattern: TPattern; const Text: string; Now, Factor: double): string;
var
  Inner: string;
  Earlier: double;
begin
  if IsNumber(Text) then
    Exit(LengthText(Pattern, Now * Factor));
  Inner := Text;
  if SplitFactor(Text, Inner, Earlier) then
    Factor := Factor * Earlier
  else
    Inner := Text;
  if Abs(Factor - 1) < FACTOR_TOLERANCE then
    Exit(Inner);
  Result := '(' + Inner + FACTOR_SEPARATOR + NumberText(Factor, FACTOR_DECIMALS);
end;

// Curve's angle at its end, which points back, as a path's direction of travel
function TurnedText(Edge: TEdgeObject): string;
var
  Formats: TFormatSettings;
begin
  Result := Edge.Field('angle2').StoredText;
  Formats := DefaultFormatSettings;
  Formats.DecimalSeparator := '.';
  if IsNumber(Result) then
    Result := NumberText(NormalizeAngle(StrToFloat(Result, Formats) + 180), ANGLE_DECIMALS)
  else
    Result := '(' + Result + ') + 180';
end;

function CheckCurve(Pattern: TPattern; Edge: TEdgeObject): string;
begin
  Result := '';
  if Edge is TEdgeCopy then
    Result := Format(rsPatternCopyOfTransform, [Edge.DisplayName, Pattern.FindNode(TEdgeCopy(Edge).TransformKey).DisplayName])
  else if (Edge.ClassType <> TCurveObject) and (Edge.ClassType <> TCurvePathObject) then
    Result := Format(rsNodeNotACurve, [Edge.DisplayName])
  else if Pattern.IsLocked(Edge) then
    Result := Format(rsPatternLocked, [Edge.DisplayName])
  else if (Edge.State <> esValid) or (Length(Edge.Segments) = 0) then
    Result := Format(rsNodeNoShape, [Edge.DisplayName]);
end;

function NodesOf(Edge: TEdgeObject): TNodes;
var
  Index: integer;
  Curve: TCubicBezier;
  Name: string;
begin
  Result := nil;
  SetLength(Result, Length(Edge.Segments) + 1);
  for Index := 0 to High(Result) do
  begin
    if Index < High(Result) then
    begin
      Curve := Edge.Segments[Index].Curve;
      Result[Index].At := Curve.P0;
      Result[Index].OutNow := Distance(Curve.P0, Curve.P1);
      Result[Index + 1].At := Curve.P3;
      Result[Index + 1].InNow := Distance(Curve.P3, Curve.P2);
    end;
    if Edge is TCurveObject then
      Continue;
    Name := Format('node%d.', [Index + 1]);
    Result[Index].Key := TCurvePathObject(Edge).NodeKeys[Index];
    Result[Index].Number := Index + 1;
    Result[Index].Angle := Edge.Field(Name + 'angle').StoredText;
    if TCurvePathObject(Edge).IsCorner(Index) then
      Result[Index].AngleIn := Edge.Field(Name + NODE_ANGLE_IN).StoredText;
    if Index > 0 then
      Result[Index].LengthIn := Edge.Field(Name + 'lengthIn').StoredText;
    if Index < High(Result) then
      Result[Index].LengthOut := Edge.Field(Name + 'lengthOut').StoredText;
  end;
  if not (Edge is TCurveObject) then
    Exit;
  Result[0].Key := Edge.StartKey;
  Result[0].Angle := Edge.Field('angle1').StoredText;
  Result[0].LengthOut := Edge.Field('length1').StoredText;
  Result[1].Key := Edge.EndKey;
  Result[1].Angle := TurnedText(Edge);
  Result[1].LengthIn := Edge.Field('length2').StoredText;
end;

// What reads a node, {12}.node3., in stored form
function NodeText(Edge: TEdgeObject; Number: integer): string;
begin
  Result := Format('{%s}.%s%d.', [Edge.Key, NODE_PREFIX, Number]);
end;

// Formulas go on reading the nodes they read, whose numbers have changed, and
// keep the value of one that is gone
procedure FollowNumbers(Pattern: TPattern; Edge: TEdgeObject; const Nodes: TNodes; Count: integer);
var
  NewNumbers: array of integer;
  Number, Index: integer;
  Reader: TEvalNode;
  Formula: TFormula;

  function Followed(const Text: string): string;
  var
    Old: integer;
    Part, Prop: string;
    Value: double;
  begin
    Result := Text;
    for Old := 1 to Count do
      if NewNumbers[Old] > 0 then
        // Marked, so that it is not changed again as another's number
        Result := StringReplace(Result, NodeText(Edge, Old), StringReplace(NodeText(Edge, NewNumbers[Old]), NODE_PREFIX, RENUMBERED + NODE_PREFIX, []),
          [rfReplaceAll, rfIgnoreCase])
      else
        for Part in NODE_PARTS do
        begin
          Prop := Format('%s%d.%s', [NODE_PREFIX, Old, Part]);
          if not Edge.HasProperty(Prop) then
            Continue;
          Value := Edge.PropertyValue(Prop);
          if (Part = NODE_ANGLE) or (Part = NODE_ANGLE_IN) then
            Prop := NumberText(Value, ANGLE_DECIMALS)
          else
            Prop := LengthText(Pattern, Value);
          Result := StringReplace(Result, NodeText(Edge, Old) + Part, Prop, [rfReplaceAll, rfIgnoreCase]);
        end;
    Result := StringReplace(Result, RENUMBERED, '', [rfReplaceAll]);
  end;

begin
  NewNumbers := nil;
  SetLength(NewNumbers, Count + 1);
  for Index := 0 to High(Nodes) do
    if Nodes[Index].Number > 0 then
      NewNumbers[Nodes[Index].Number] := Index + 1;
  for Reader in Pattern.AllNodes do
    for Number := 0 to Reader.FieldCount - 1 do
    begin
      Formula := Reader.Fields[Number].Formula;
      if (Pos('{' + Edge.Key + '}.', Formula.StoredText) > 0) and (Followed(Formula.StoredText) <> Formula.StoredText) then
        Formula.ParseStored(Followed(Formula.StoredText));
    end;
end;

function Replaced(Pattern: TPattern; Edge: TEdgeObject; const Nodes: TNodes): TCurvePathObject;
var
  Keys, Names, Texts: TStringArray;
  Corners: array of boolean;
  Index: integer;
  Name: string;

  procedure Put(const Part, Text: string);
  begin
    Insert(Name + Part, Names, Length(Names));
    Insert(Text, Texts, Length(Texts));
  end;

begin
  Keys := nil;
  Names := nil;
  Texts := nil;
  Corners := nil;
  SetLength(Corners, Length(Nodes));
  for Index := 0 to High(Nodes) do
  begin
    Insert(Nodes[Index].Key, Keys, Length(Keys));
    Name := Format('node%d.', [Index + 1]);
    Corners[Index] := (Index > 0) and (Index < High(Nodes)) and (Nodes[Index].AngleIn <> '');
    if Corners[Index] then
      Put(NODE_ANGLE_IN, Nodes[Index].AngleIn);
    Put('angle', Nodes[Index].Angle);
    if Index > 0 then
      Put('lengthIn', Nodes[Index].LengthIn);
    if Index < High(Nodes) then
      Put('lengthOut', Nodes[Index].LengthOut);
  end;
  // While the edge still has the values of what goes
  if Edge is TCurvePathObject then
    FollowNumbers(Pattern, Edge, Nodes, Length(TCurvePathObject(Edge).NodeKeys));
  Result := TCurvePathObject.Create(Edge.Key, Keys, Corners);
  if not Pattern.ReplaceEdge(Edge, Result, Names, Texts) then
    Result := nil;
end;

// Cuts segment Segment at T, with the node at the cut on the point Key
function Inserted(Pattern: TPattern; Edge: TEdgeObject; Segment: integer; Cut: double; const Key: string): TCurvePathObject;
var
  Nodes: TNodes;
  Added: TNode;
  First, Second: TCubicBezier;
  Tangent: TVec2;
begin
  Nodes := NodesOf(Edge);
  Edge.Segments[Segment].Curve.Split(Cut, First, Second);
  Tangent := Edge.Segments[Segment].Curve.TangentAt(Cut);
  Added := Default(TNode);
  Added.Key := Key;
  Added.Angle := NumberText(NormalizeAngle(AngleBetween(Vec2(0, 0), Tangent)), ANGLE_DECIMALS);
  Added.LengthIn := LengthText(Pattern, Distance(First.P3, First.P2));
  Added.LengthOut := LengthText(Pattern, Distance(Second.P0, Second.P1));
  Nodes[Segment].LengthOut := Scaled(Pattern, Nodes[Segment].LengthOut, Nodes[Segment].OutNow, Cut);
  Nodes[Segment + 1].LengthIn := Scaled(Pattern, Nodes[Segment + 1].LengthIn, Nodes[Segment + 1].InNow, 1 - Cut);
  Insert(Added, Nodes, Segment + 1);
  Result := Replaced(Pattern, Edge, Nodes);
end;

// The nearest place on the curve, as its segment and where in it
procedure NearestPlace(Edge: TEdgeObject; const At: TVec2; out Segment: integer; out Cut: double);
var
  Index: integer;
  Param, Away, Best: double;
begin
  Segment := 0;
  Cut := 0;
  Best := Infinity;
  for Index := 0 to High(Edge.Segments) do
  begin
    Param := Edge.Segments[Index].Curve.ClosestParam(At);
    Away := Distance(Edge.Segments[Index].Curve.PointAt(Param), At);
    if Away < Best then
    begin
      Best := Away;
      Segment := Index;
      Cut := Param;
    end;
  end;
end;

function InsertNode(Pattern: TPattern; Edge: TEdgeObject; const PointId: string): TCurvePathObject;
var
  Reason, Key: string;
  Point: TEvalNode;
  Node: TNode;
  Segment: integer;
  Cut: double;
begin
  Result := nil;
  Reason := CheckCurve(Pattern, Edge);
  // A repeat's point that nothing used yet gets its ID, and keeps its place
  Key := Pattern.UsePoint(PointId);
  if (Reason = '') and not Pattern.CheckPoint(Key) then
    Reason := Pattern.LastError;
  if Reason = '' then
  begin
    Point := Pattern.FindNode(Key);
    for Node in NodesOf(Edge) do
      if Node.Key = Key then
        Reason := Format(rsNodeAlready, [Edge.DisplayName, Point.DisplayName]);
    if Pattern.Reaches(Point, Edge) then
      Reason := Format(rsNodeReads, [Point.DisplayName, Edge.DisplayName, Edge.DisplayName])
    else if (Reason = '') and not Point.HasResult and not (Point is TRepeatPoint) then
      Reason := Format(rsNodeNoPlace, [Point.DisplayName]);
  end;
  if Reason = '' then
  begin
    NearestPlace(Edge, TPointObject(Point).Position, Segment, Cut);
    if ((Segment = 0) and (Cut <= 0)) or ((Segment = High(Edge.Segments)) and (Cut >= 1)) then
      Reason := Format(rsNodeAtEnd, [Point.DisplayName, Edge.DisplayName]);
  end;
  if Reason <> '' then
  begin
    Pattern.SetError(Reason);
    Exit;
  end;
  Result := Inserted(Pattern, Edge, Segment, EnsureRange(Cut, MIN_NODE_SHARE, 1 - MIN_NODE_SHARE), Key);
end;

function InsertNodeAt(Pattern: TPattern; Edge: TEdgeObject; Position: double): TCurvePathObject;
var
  Reason: string;
  Segment: integer;
  Start, Along, Cut: double;
  At: TVec2;
  Nodes: TNodes;
  Point: TOffsetPoint;
begin
  Result := nil;
  Reason := CheckCurve(Pattern, Edge);
  Segment := 0;
  Start := 0;
  if Reason = '' then
  begin
    while (Segment < High(Edge.Segments)) and (Position > Start + Edge.Segments[Segment].Curve.Length) do
    begin
      Start := Start + Edge.Segments[Segment].Curve.Length;
      Inc(Segment);
    end;
    Along := Position - Start;
    if (Along < MIN_NODE_GAP) or (Along > Edge.Segments[Segment].Curve.Length - MIN_NODE_GAP) then
      Reason := Format(rsNodeTooNear, [Edge.DisplayName]);
  end;
  if Reason <> '' then
  begin
    Pattern.SetError(Reason);
    Exit;
  end;
  Cut := Edge.Segments[Segment].Curve.ParamAtLength(Along);
  At := Edge.Segments[Segment].Curve.PointAt(Cut);
  Nodes := NodesOf(Edge);
  Point := Pattern.AddOffsetPoint('', Nodes[Segment].Key, omCartesian, LengthText(Pattern, At.X - Nodes[Segment].At.X),
    LengthText(Pattern, At.Y - Nodes[Segment].At.Y));
  if Assigned(Point) then
    Result := Inserted(Pattern, Edge, Segment, Cut, Point.Key);
end;

// Where the node at Index lies between its neighbours: its handles say, as
// cutting a curve divides them, or else the distances do
function NodeShare(const Nodes: TNodes; Index: integer): double;
var
  Before, After: double;
begin
  if (Nodes[Index].InNow > DEFAULT_TOLERANCE) and (Nodes[Index].OutNow > DEFAULT_TOLERANCE) then
    Exit(Nodes[Index].InNow / (Nodes[Index].InNow + Nodes[Index].OutNow));
  Before := Distance(Nodes[Index - 1].At, Nodes[Index].At);
  After := Distance(Nodes[Index].At, Nodes[Index + 1].At);
  if Before + After <= DEFAULT_TOLERANCE then
    Exit(1 / 2);
  Result := EnsureRange(Before / (Before + After), MIN_NODE_SHARE, 1 - MIN_NODE_SHARE);
end;

// The nodes left, or the reason
function NodesWithout(Pattern: TPattern; Edge: TEdgeObject; const PointIds: TStringArray; out Reason: string): TNodes;
var
  Id: string;
  Index: integer;
  Found: boolean;
  Share: double;
begin
  Result := nil;
  Reason := CheckCurve(Pattern, Edge);
  if Reason <> '' then
    Exit;
  Result := NodesOf(Edge);
  for Id in PointIds do
  begin
    Found := False;
    for Index := High(Result) - 1 downto 1 do
      if Result[Index].Key = Id then
      begin
        Found := True;
        Share := NodeShare(Result, Index);
        Result[Index - 1].LengthOut := Scaled(Pattern, Result[Index - 1].LengthOut, Result[Index - 1].OutNow, 1 / Share);
        Result[Index - 1].OutNow := Result[Index - 1].OutNow / Share;
        Result[Index + 1].LengthIn := Scaled(Pattern, Result[Index + 1].LengthIn, Result[Index + 1].InNow, 1 / (1 - Share));
        Result[Index + 1].InNow := Result[Index + 1].InNow / (1 - Share);
        Delete(Result, Index, 1);
      end;
    if not Found then
      Reason := Format(rsNodeNotInner, [Pattern.FindNode(Id).DisplayName, Edge.DisplayName]);
  end;
  for Index := 1 to High(Result) do
    if (Reason = '') and (Result[Index].Key = Result[Index - 1].Key) then
      Reason := Format(rsNodeLeavesPair, [Edge.DisplayName, Pattern.FindNode(Result[Index].Key).DisplayName]);
end;

function RemoveNodesRefusal(Pattern: TPattern; Edge: TEdgeObject; const PointIds: TStringArray): string;
begin
  NodesWithout(Pattern, Edge, PointIds, Result);
end;

function RemoveNodes(Pattern: TPattern; Edge: TEdgeObject; const PointIds: TStringArray): TCurvePathObject;
var
  Nodes: TNodes;
  Reason: string;
begin
  Nodes := NodesWithout(Pattern, Edge, PointIds, Reason);
  if Reason = '' then
    Exit(Replaced(Pattern, Edge, Nodes));
  Pattern.SetError(Reason);
  Result := nil;
end;

// The nodes changed, or the reason
function NodesCornered(Pattern: TPattern; Edge: TEdgeObject; const PointIds: TStringArray; Corner: boolean;
  out Reason: string): TNodes;
var
  Id: string;
  Index: integer;
  Found: boolean;
begin
  Result := nil;
  Reason := CheckCurve(Pattern, Edge);
  if (Reason = '') and not (Edge is TCurvePathObject) then
    Reason := Format(rsNodeNotAPath, [Edge.DisplayName]);
  if Reason <> '' then
    Exit;
  Result := NodesOf(Edge);
  for Id in PointIds do
  begin
    Found := False;
    for Index := 1 to High(Result) - 1 do
      if Result[Index].Key = Id then
      begin
        Found := True;
        if Corner and (Result[Index].AngleIn <> '') then
          Reason := Format(rsNodeAlreadyCorner, [Pattern.FindNode(Id).DisplayName, Edge.DisplayName])
        else if not Corner and (Result[Index].AngleIn = '') then
          Reason := Format(rsNodeAlreadySmooth, [Pattern.FindNode(Id).DisplayName, Edge.DisplayName])
        else if Corner then
          Result[Index].AngleIn := Result[Index].Angle
        else
          Result[Index].AngleIn := '';
      end;
    if not Found then
      Reason := Format(rsNodeNotInner, [Pattern.FindNode(Id).DisplayName, Edge.DisplayName]);
    if Reason <> '' then
      Exit;
  end;
end;

function SetCornerRefusal(Pattern: TPattern; Edge: TEdgeObject; const PointIds: TStringArray; Corner: boolean): string;
begin
  NodesCornered(Pattern, Edge, PointIds, Corner, Result);
end;

function SetCorner(Pattern: TPattern; Edge: TEdgeObject; const PointIds: TStringArray; Corner: boolean): TCurvePathObject;
var
  Nodes: TNodes;
  Reason: string;
begin
  Nodes := NodesCornered(Pattern, Edge, PointIds, Corner, Reason);
  if Reason = '' then
    Exit(Replaced(Pattern, Edge, Nodes));
  Pattern.SetError(Reason);
  Result := nil;
end;

end.
